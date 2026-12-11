// Headless region travel carry probe. Test-only: native_probe.py appends it to
// a temporary copy of civ13.dme. It checks which items can travel between
// regions and that a character payload rebuilds them exactly: packaged food,
// medicine, tools, unloaded guns and magazines by round count.
var/global/datum/region_carry_probe/region_carry_probe = new

/datum/region_carry_probe
	var/list/checks = list()
	var/phase = "startup"
	var/started_tod = 0

/datum/region_carry_probe/New()
	if (!all_species || !all_species.len)
		makeDatumRefLists()
	if (!config)
		load_configuration()
		initialize_chemical_reagents()
		initialize_chemical_reactions()
	if (config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	started_tod = world.timeofday
	spawn(10)
		drive()

/datum/region_carry_probe/proc/mark(name)
	phase = name

/datum/region_carry_probe/proc/pass(name, list/details = null)
	checks += list(list("check" = name, "passed" = TRUE, "details" = details))

/datum/region_carry_probe/proc/require(condition, message)
	if (!condition)
		throw EXCEPTION(message)

/datum/region_carry_probe/proc/wait_for(datum/target, proc_name, deadline_ds, message)
	var/until = world.time + deadline_ds
	while (!call(target, proc_name)())
		if (world.time > until)
			throw EXCEPTION(message)
		sleep(5)

/datum/region_carry_probe/proc/game_playing()
	return ticker && ticker.current_state == GAME_STATE_PLAYING

/datum/region_carry_probe/proc/scheduler_ready()
	return ticker && processScheduler && processes && ticker.current_state >= GAME_STATE_PREGAME

/datum/region_carry_probe/proc/unload(obj/item/weapon/gun/projectile/G)
	for (var/atom/movable/A in G.contents)
		qdel(A)
	G.ammo_magazine = null
	G.chambered = null
	if (islist(G.loaded))
		G.loaded.Cut()

/datum/agent_character/manual_label_probe
	var/label

/datum/agent_character/manual_label_probe/answer_prompt(message, title, default, kind, list/choices, can_cancel)
	return label

/datum/region_carry_probe/proc/manual_cover(turf/site)
	var/mob/living/human/traveler = new(site)
	traveler.persistence_owner_ckey = "manualcoverprobe"
	var/obj/item/weapon/book/node_book/book = create_node_book(site, "basic_tools")
	var/obj/item/weapon/storage/backpack/bag = new(site)
	traveler.equip_to_slot_or_del(bag, slot_back)
	traveler.put_in_l_hand(book)
	var/obj/item/weapon/book/node_book/packed = create_node_book(bag, book.node_id)
	var/obj/item/weapon/book/node_book/plain = create_node_book(site, book.node_id)
	traveler.put_in_r_hand(plain)
	var/datum/agent_character/manual_label_probe/prompt = new
	prompt.body = traveler
	agent_characters[traveler] = prompt
	usr = traveler
	prompt.label = "Workshop copy"
	book.rename()
	prompt.label = initial(packed.name)
	packed.rename()
	agent_characters -= traveler
	require(book.name == "Workshop copy" && packed.name == initial(packed.name), "Rename book did not label both copies")
	var/list/items = traveler.region_travel_items()
	require(islist(items), "renamed manual blocked departure")
	var/list/P = region_travel_decode(traveler.region_travel_payload(items))
	require(P && P["v"] >= 2, "manual transfer lost its knowledge version")
	var/mob/living/human/arrived = region_travel_build(P, locate(37, 37, 1))
	var/obj/item/weapon/book/node_book/held_copy = arrived?.l_hand
	var/obj/item/weapon/book/node_book/packed_copy = locate() in arrived.back
	var/obj/item/weapon/book/node_book/plain_copy = arrived.r_hand
	require(istype(held_copy) && istype(plain_copy) && istype(packed_copy) && arrived.back.contents.len == 1, "manual missing or duplicated at arrival")
	require(held_copy.node_id == book.node_id && packed_copy.node_id == book.node_id && plain_copy.node_id == book.node_id && plain_copy.name == plain.name, "manual subject or unlabeled control changed")
	var/map_storage/storage = new("manual-cover")
	var/savefile/F = new("manual-cover.sav")
	F["/format_version"] << 3
	storage.saving_z = 1
	var/book_ref = storage.BuildVarDirectory(F, book, 1)
	storage.clear_bookkeeping()
	del(F)
	F = new("manual-cover.sav")
	storage.loading_z = 1
	var/obj/item/weapon/book/node_book/reloaded = storage.Load_Entry(F, book_ref, null, site)
	for(var/datum/loaded in storage.all_loaded.Copy()) loaded.after_load()
	require(istype(reloaded) && reloaded.node_id == book.node_id, "save lost the manual or subject")
	require(held_copy.name == book.name && packed_copy.name == packed.name && reloaded.name == book.name, "manual covers after travel: '[held_copy.name]', '[packed_copy.name]'; after load: '[reloaded.name]'")
	// A save made before explicit cover labels still carries the name written by Rename book.
	F.cd = storage.entry_path(F, book_ref)
	F.dir -= "cover_label"
	storage.clear_bookkeeping()
	var/obj/item/weapon/book/node_book/legacy = storage.Load_Entry(F, book_ref, null, site)
	legacy.after_load()
	require(legacy.name == book.name && legacy.node_id == book.node_id, "legacy saved cover did not survive reload")
	var/obj/item/weapon/book/node_book/onward = region_travel_make_worn(region_travel_worn_kind(legacy), 1, site)
	require(istype(onward) && onward.name == book.name && onward.node_id == book.node_id, "legacy saved label did not travel onward")
	var/obj/item/weapon/book/node_book/old_copy = create_node_book(site, book.node_id)
	old_copy.name = "Workshop copy"
	var/obj/item/weapon/book/node_book/old_arrival = region_travel_make_worn(region_travel_worn_kind(old_copy), 1, site)
	require(istype(old_arrival) && old_arrival.name == old_copy.name && old_arrival.node_id == old_copy.node_id, "cover saved in name alone was lost on transfer")
	legacy.node_id = null
	legacy.after_load()
	require(legacy.name == "unreadable recipe manual", "a label hid an invalid subject")
	pass("manual_cover")

/datum/region_carry_probe/proc/book_illustrations(turf/site)
	var/mob/living/human/artist = new(site)
	artist.persistence_owner_ckey = "illustratedbookprobe"
	var/obj/item/weapon/book/book = new(site)
	var/obj/item/weapon/book/node_compendium/folio = new(site)
	folio.node_ids = list("basic_tools", "primitive_construction")
	artist.put_in_r_hand(book)
	artist.put_in_l_hand(folio)
	var/obj/item/weapon/storage/backpack/bag = new(site)
	artist.equip_to_slot_or_del(bag, slot_back)
	var/obj/item/weapon/paper/page = new(bag)
	var/obj/item/weapon/book/node_book/manual = create_node_book(bag, "basic_tools")
	var/list/ink = list("w" = 32, "h" = 32, "palette" = "#ffffff,#000000", "data" = painting_pack(painting_repeat("0", 512) + painting_repeat("1", 512)), "title" = "Bridge plan", "by" = "Ada", "ckey" = "artist", "date" = "2026-12-11")
	var/list/dye = list("w" = 64, "h" = 64, "palette" = "#ffffff,#3366aa", "data" = painting_pack(painting_repeat("1", 4096)), "title" = "Survey", "imported" = 1)
	require(drawing_add(book, ink.Copy()) && drawing_add(book, dye.Copy()) && drawing_add(folio, dye.Copy()) && drawing_add(page, ink.Copy()) && drawing_add(manual, ink.Copy()), "could not draw the source pages")
	var/list/items = artist.region_travel_items()
	require(islist(items), "illustrated items blocked departure")
	var/list/P = region_travel_decode(artist.region_travel_payload(items))
	require(P && P["v"] >= 2, "illustrated compendium lost its knowledge version")
	var/mob/living/human/arrived = region_travel_build(P, locate(39,39,1))
	var/obj/item/weapon/book/book_copy = arrived?.r_hand
	var/obj/item/weapon/book/node_compendium/folio_copy = arrived?.l_hand
	var/obj/item/weapon/paper/page_copy = locate() in arrived.back
	var/obj/item/weapon/book/node_book/manual_copy = locate() in arrived.back
	require(istype(book_copy) && istype(folio_copy) && istype(page_copy) && istype(manual_copy) && arrived.back.contents.len == 2, "missing or duplicated illustrated item")
	require(json_encode(book_copy.drawings) == json_encode(book.drawings) && json_encode(folio_copy.drawings) == json_encode(folio.drawings), "a held book lost its drawings or artist details")
	require(json_encode(manual_copy.drawings) == json_encode(manual.drawings) && json_encode(page_copy.drawings) == json_encode(page.drawings), "a packed manual or page lost its illustration")
	require(manual_copy.node_id == manual.node_id && json_encode(folio_copy.node_ids) == json_encode(folio.node_ids), "illustrated books lost their subjects")
	for(var/obj/item/I in list(book_copy, folio_copy, page_copy, manual_copy))
		require(I in drawing_holders, "[I.type] missing from the drawing registry")
	var/obj/item/weapon/book/node_compendium/legacy = region_travel_make_item("compendium:[json_encode(folio.node_ids)]", 1, site)
	require(istype(legacy) && !length(legacy.drawings) && json_encode(legacy.node_ids) == json_encode(folio.node_ids), "a legacy compendium changed")
	var/list/record = region_travel_generic_record(region_travel_generic_kind(page))
	record["v"]["drawings"] = list(ink, ink, ink)
	require(!region_travel_generic_record_valid(record), "paper accepted too many drawings")
	var/list/incomplete = ink.Copy()
	incomplete["data"] = "1"
	record["v"]["drawings"] = list(incomplete)
	require(!region_travel_generic_record_valid(record), "an incomplete drawing was accepted")
	pass("book_illustrations")

/datum/region_carry_probe/proc/require_bag_craft(obj/item/restored, obj/item/source_bag, label)
	require(restored.crafted_by == source_bag.crafted_by && restored.masterwork == source_bag.masterwork, "[label]: arriving bag lost its maker or masterwork mark")
	require(abs(restored.maker_quality - source_bag.maker_quality) < 0.0001 && abs(restored.crafting_quality - source_bag.crafting_quality) < 0.0001, "[label]: arriving bag's quality changed")

/datum/region_carry_probe/proc/tailored_backpack(turf/site)
	for(var/test_case in list("plain", "styled", "leave_behind", "legacy", "invalid_quality"))
		var/mob/living/human/traveler = new(site)
		traveler.persistence_owner_ckey = "bagprobe[ckey(test_case)]"
		var/obj/item/weapon/storage/backpack/bag = new(site)
		traveler.equip_to_slot_or_del(bag, slot_back)
		var/obj/item/weapon/flint/flint = new(bag)
		var/obj/item/weapon/crowbar/crowbar = new(bag)
		var/list/left = test_case == "leave_behind" ? list(crowbar) : null
		if(left) new /obj/false_bottom(bag)
		bag.bag_style = test_case == "plain" ? null : bag_style_text(list("#3e5a86", null, "#d6c050"))
		bag.bag_style_refresh()
		if(test_case != "plain") bag.set_crafted_quality(1.12, TRUE, "Mira Flax", 1.08)
		var/obj/item/weapon/storage/backpack/satchel/held
		if(test_case == "styled")
			held = new(site)
			held.bag_style = bag_style_text(list(null, "#a8342c", null))
			held.bag_style_refresh()
			held.set_crafted_quality(0.87, FALSE, "Tess Reed", 0.94)
			traveler.put_in_l_hand(held)
		var/list/carried = traveler.region_travel_items(left)
		require(islist(carried) && carried["back"] == bag, "[test_case]: backpack missing from departure")
		var/list/payload = region_travel_decode(traveler.region_travel_payload(carried, null, FALSE, null, left))
		require(payload, "[test_case]: backpack payload refused")
		if(test_case == "plain") require(!("bag_styles" in payload) && !("bag_craft" in payload), "a plain bag changed the legacy payload")
		if(test_case == "legacy")
			payload.Remove("bag_styles", "bag_craft")
		if(test_case == "invalid_quality")
			payload["bag_craft"]["back"]["maker_quality"] = 3
		var/expected_style = test_case == "legacy" ? null : bag.bag_style
		var/mob/living/human/arrived = region_travel_build(payload, locate(24, 24, 1))
		var/obj/item/weapon/storage/backpack/restored = arrived?.back
		require(restored && restored.type == bag.type && restored != bag, "[test_case]: wrong backpack at arrival")
		require(restored.contents.len == (left ? 1 : 2) && (locate(/obj/item/weapon/flint) in restored) && (!!(locate(/obj/item/weapon/crowbar) in restored) == !left), "[test_case]: backpack contents changed")
		if(test_case in list("legacy", "invalid_quality"))
			require(isnull(restored.crafted_by) && !restored.masterwork && restored.maker_quality == 1 && restored.crafting_quality == 1, "[test_case]: backpack did not keep its default quality")
		else
			require_bag_craft(restored, bag, test_case)
		require(restored.bag_style == expected_style, "[test_case]: arrived with style '[restored.bag_style]', expected '[expected_style]'")
		var/layers = expected_style ? 2 : 0
		require(length(restored.bag_style_overlays) == layers && length(bag_style_layers(restored, TRUE)) == layers, "[test_case]: loose or worn dye layers changed")
		if(held)
			var/obj/item/weapon/storage/backpack/satchel/restored_hand = arrived.l_hand
			require(istype(restored_hand) && restored_hand.bag_style == held.bag_style && length(restored_hand.bag_style_overlays) == 1, "the held satchel lost its own strap colour")
			require_bag_craft(restored_hand, held, "held satchel")
		require(flint.loc == bag && crowbar.loc == bag, "[test_case]: capturing the backpack moved an item")
	pass("tailored_backpack")

/datum/region_carry_probe/proc/tailored_cart_cargo(turf/site, cart_type)
	var/mob/living/human/traveler = new(site)
	traveler.persistence_owner_ckey = cart_type == /obj/structure/closet/crate/travois ? "travoisdyer" : "cartdyer"
	var/obj/structure/closet/crate/cart = new cart_type(site)
	var/obj/item/weapon/storage/backpack/bag = new(cart)
	var/obj/item/weapon/storage/backpack/plain = new(cart)
	new /obj/item/weapon/flint(bag)
	new /obj/item/weapon/crowbar(plain)
	bag.bag_style = bag_style_text(list("#3e5a86", null, "#d6c050"))
	bag.bag_style_refresh()
	traveler.pulling = cart
	cart.pulledby = traveler
	var/obj/structure/region_gate/land_edge/gate = new(site)
	gate.crossing = list("east", 0.5, "beta")
	var/list/packed = gate.travel_extra(traveler)
	var/list/payload = region_travel_decode(traveler.region_travel_payload(list(), extra = packed))
	require(payload && payload["cart"] && length(payload["cart_cargo_ids"]) == 2 && cart.loc == gate, "crossing did not take the loaded cart")
	var/list/styles = payload["cart_bag_styles"]
	require(islist(styles) && styles.len == 1 && styles[bag.region_cart_cargo_id] == bag.bag_style, "dyes must belong only to the tailored cargo bag")
	var/turf/destination = locate(31, 31, 1)
	var/mob/living/human/arrived = region_travel_build(payload, destination)
	require(istype(arrived), "cart traveler did not arrive")
	region_edge_arrived(arrived, payload, TRUE)
	var/obj/structure/closet/crate/restored
	for(var/obj/structure/closet/crate/C in range(1, arrived))
		if(C.region_cart_id == payload["cart_id"]) restored = C
	require(istype(restored, cart_type) && restored != cart && restored.contents.len == 2, "wrong cart or cargo count at arrival")
	var/obj/item/weapon/storage/backpack/dyed_back
	var/obj/item/weapon/storage/backpack/plain_back
	for(var/obj/item/weapon/storage/backpack/B in restored)
		if(B.region_cart_cargo_id == bag.region_cart_cargo_id) dyed_back = B
		if(B.region_cart_cargo_id == plain.region_cart_cargo_id) plain_back = B
	require(istype(dyed_back) && istype(plain_back) && dyed_back.contents.len == 1 && (locate(/obj/item/weapon/flint) in dyed_back) && plain_back.contents.len == 1 && (locate(/obj/item/weapon/crowbar) in plain_back), "packed items or identities lost")
	require(!plain_back.bag_style && !length(plain_back.bag_style_overlays), "plain control gained dyes")
	require(dyed_back.bag_style == bag.bag_style && length(dyed_back.bag_style_overlays) == 2, "cart bag arrived with style '[dyed_back.bag_style]' and [length(dyed_back.bag_style_overlays)] layers, expected [bag.bag_style] and 2 layers")

	var/obj/structure/closet/crate/legacy = region_edge_cart_build(payload["cart"], locate(34, 34, 1), payload["cart_id"], payload["cart_cargo_ids"])
	require(istype(legacy) && legacy.contents.len == 2, "legacy cart did not restore both bags")
	for(var/obj/item/weapon/storage/backpack/B in legacy)
		require(!B.bag_style && length(B.contents) == 1, "legacy cargo gained dye or lost its contents")

/datum/region_carry_probe/proc/drive()
	var/failure = null
	var/failed_phase = null
	try
		mark("startup")
		wait_for(src, "scheduler_ready", 9000, "Scheduler/ticker never became ready")
		ticker.admin_started = TRUE
		if (ticker.pregame_timeleft > 1)
			ticker.pregame_timeleft = 1
		wait_for(src, "game_playing", 3000, "Round did not reach PLAYING")
		var/turf/T = locate(10, 10, 1)

		mark("tailored backpack")
		tailored_backpack(T)
		mark("tailored_cart_cargo")
		for(var/cart_type in list(/obj/structure/closet/crate/cart, /obj/structure/closet/crate/travois))
			tailored_cart_cargo(T, cart_type)
		pass("tailored_cart_cargo")

		mark("kinds")
		var/obj/item/weapon/reagent_containers/food/drinks/can/cola/cola = new(T)
		var/obj/item/weapon/reagent_containers/food/snacks/cracker/cracker = new(T)
		var/obj/item/weapon/crowbar/crowbar = new(T)
		var/obj/item/weapon/gun/projectile/pistol/glock17/gun = new(T)
		var/obj/item/ammo_magazine/glock17/mag = new(T)
		var/obj/item/stack/medical/bruise_pack/pack = new(T, 5)
		var/obj/item/clothing/head/helmet/kevlarhelmet/helmet = new(T)
		require(region_travel_item_kind(cola) == "type", "fresh cola: [region_travel_item_kind(cola)]")
		require(region_travel_item_kind(cracker) == "type", "fresh cracker")
		require(region_travel_item_kind(crowbar) == "type", "crowbar")
		require(region_travel_item_kind(pack) == "stack:bruise_pack", "bruise pack: [region_travel_item_kind(pack)]")
		require(region_travel_item_kind(helmet) == "type", "helmet")
		require(region_travel_item_kind(mag) == "ammo:[mag.type]", "full magazine: [region_travel_item_kind(mag)]")
		require(region_travel_ammo_count(mag) == mag.max_ammo, "full magazine count [region_travel_ammo_count(mag)]")
		pass("carry_kinds")

		mark("refusals")
		require(isnull(region_travel_item_kind(gun)), "loaded gun would travel")
		var/obj/item/weapon/reagent_containers/food/drinks/can/cola/sipped = new(T)
		sipped.reagents.remove_any(5)
		require(isnull(region_travel_item_kind(sipped)), "sipped cola would travel")
		var/obj/item/weapon/reagent_containers/food/snacks/cracker/bitten = new(T)
		bitten.bitecount = 1
		require(isnull(region_travel_item_kind(bitten)), "bitten cracker would travel")
		var/obj/item/stack/medical/bruise_pack/bint/bint = new(T, 3)
		require(isnull(region_travel_item_kind(bint)), "bandage subtype would travel")
		var/obj/item/weapon/storage/backpack/bag = new(T)
		require(isnull(region_travel_item_kind(bag)), "backpack would travel")
		var/obj/item/ammo_magazine/glock17/mixed = new(T)
		mixed.stored_ammo += new /obj/item/ammo_casing(mixed)
		require(isnull(region_travel_item_kind(mixed)), "magazine with foreign contents would travel")
		pass("refusals")

		mark("payload")
		unload(gun)
		require(region_travel_item_kind(gun) == "type", "unloaded gun: [region_travel_item_kind(gun)]")
		for (var/i in 1 to 3)
			var/obj/item/ammo_casing/C = mag.stored_ammo[mag.stored_ammo.len]
			mag.stored_ammo.len--
			qdel(C)
		var/rounds = region_travel_ammo_count(mag)
		require(rounds == mag.max_ammo - 3, "partial magazine count [rounds]")
		var/mob/living/human/H = new(T)
		H.persistence_owner_ckey = "carryprobe"
		var/list/items = list("l_hand" = mag, "r_hand" = gun, "l_store" = pack, "r_store" = cola, "head" = helmet, "belt" = crowbar, "id" = cracker)
		var/payload = H.region_travel_payload(items)
		var/list/P = region_travel_decode(payload)
		require(P, "payload did not decode: [payload]")
		require(P["items"].len == 7, "payload items [P["items"].len]")
		var/list/bad = list("v" = 1, "kind" = "character", "owner" = "carryprobe", "name" = "Probe", "gender" = MALE, "age" = 30, "look" = list(), "skills" = list(), "nutrition" = 100, "water" = 100,
			"items" = list(list("l_hand", "ammo:/obj/item/ammo_magazine/glock17", 999)))
		require(!region_travel_decode(json_encode(bad)), "overfull magazine decoded")
		bad["items"] = list(list("l_hand", "/obj/item/weapon/storage/backpack", 1))
		require(!region_travel_decode(json_encode(bad)), "backpack decoded")
		pass("payload_roundtrip", list("bytes" = length(payload)))

		mark("rebuild")
		var/turf/D = locate(20, 20, 1)
		var/mob/living/human/built = region_travel_build(P, D)
		var/list/found = list()
		for (var/obj/item/I in built.contents + D.contents)
			found += I
		var/obj/item/ammo_magazine/glock17/newmag = locate() in found
		require(newmag && region_travel_ammo_count(newmag) == rounds, "rebuilt magazine holds [newmag ? region_travel_ammo_count(newmag) : "nothing"], expected [rounds]")
		var/obj/item/weapon/gun/projectile/pistol/glock17/newgun = locate() in found
		require(newgun && !newgun.contents.len && !newgun.ammo_magazine, "rebuilt gun missing or loaded")
		var/obj/item/stack/medical/bruise_pack/newpack = locate() in found
		require(newpack && newpack.type == /obj/item/stack/medical/bruise_pack && newpack.amount == 5, "rebuilt bruise pack wrong")
		require(locate(/obj/item/weapon/reagent_containers/food/drinks/can/cola) in found, "cola missing")
		require(locate(/obj/item/weapon/crowbar) in found, "crowbar missing")
		require(locate(/obj/item/weapon/reagent_containers/food/snacks/cracker) in found, "cracker missing")
		require(locate(/obj/item/clothing/head/helmet/kevlarhelmet) in found, "helmet missing")
		pass("rebuild")

		mark("whole_items")
		// What the HMS gnome 2's crew could not take (2026-11-15) travels whole.
		var/mob/living/human/V = new(T)
		V.persistence_owner_ckey = "carryprobevoyager"
		var/obj/item/clothing/suit/prehistoricfurcoat/coat = new(T)
		coat.name = "Ada's pelt coat"
		var/obj/item/clothing/under/leaves_skirt/au_naturel/leaves = new(T)
		var/obj/item/weapon/storage/backpack/pack_basket/basket = new(T)
		var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin/skin = new(T)
		skin.reagents.add_reagent("water", 25)
		var/obj/item/weapon/paddle/paddle = new(T)
		var/obj/item/weapon/book/master = create_stone_age_master_book(T)
		var/chapters = master.research_chapters
		var/obj/item/stack/material/bone/bones = new(T, 7)
		var/obj/item/stack/ore/iron/ore = new(T, 4)
		var/obj/item/weapon/storage/backpack/pack_basket/inner = new(T)
		var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin/skin2 = new(T)
		skin2.reagents.add_reagent("water", 10)
		inner.handle_item_insertion(skin2, TRUE)
		for (var/obj/item/I in list(bones, ore, inner))
			basket.handle_item_insertion(I, TRUE)
		require(basket.contents.len == 3, "basket holds [basket.contents.len]")
		V.equip_to_slot_or_del(leaves, slot_w_uniform)
		V.equip_to_slot_or_del(coat, slot_wear_suit)
		V.equip_to_slot_or_del(basket, slot_back)
		V.equip_to_slot_or_del(skin, slot_wear_id)
		V.put_in_l_hand(paddle)
		V.put_in_r_hand(master)
		require(V.w_uniform == leaves && V.wear_id == skin, "probe could not dress the voyager")
		var/list/carried = V.region_travel_items()
		require(islist(carried), "voyager refused: [carried]")
		var/list/kinds = list()
		for (var/slot_name in carried)
			kinds[slot_name] = copytext(region_travel_worn_kind(carried[slot_name]), 1, 300)
		require(copytext(kinds["l_hand"], 1, 6) == "item:" && (copytext(kinds["back"], 1, 5) == "bag:" || copytext(kinds["back"], 1, 6) == "item:"), "kinds [json_encode(kinds)]")
		// An untouched crowbar still travels by type alone.
		require(region_travel_worn_kind(new /obj/item/weapon/crowbar(T)) == "type", "plain crowbar is no longer a plain type")
		var/list/VP = region_travel_decode(V.region_travel_payload(carried))
		require(VP, "voyager payload did not decode")
		var/turf/D2 = locate(30, 30, 1)
		var/mob/living/human/arrived = region_travel_build(VP, D2)
		var/list/got = list()
		for (var/obj/item/I in arrived.contents + D2.contents)
			got += I
		var/obj/item/clothing/suit/prehistoricfurcoat/newcoat = locate() in got
		require(newcoat && newcoat.name == "Ada's pelt coat" && newcoat.icon_state == coat.icon_state, "coat came back as [newcoat ? "[newcoat.name]/[newcoat.icon_state]" : "nothing"], sent [coat.icon_state]: [kinds["suit"]]")
		// The coat picks its colour as it is made, so its colour always travels.
		var/list/coat_defaults = region_travel_generic_defaults[coat.type]
		require(coat_defaults && coat_defaults["icon_state"] == "\[random]", "coat colour not seen as random: [coat_defaults ? coat_defaults["icon_state"] : "no samples"]")
		// Dressed from the skin out: the leaves under the coat, the waterskin on them.
		require(istype(arrived.w_uniform, /obj/item/clothing/under/leaves_skirt/au_naturel) && arrived.wear_suit, "arrived undressed: uniform [arrived.w_uniform], suit [arrived.wear_suit]")
		require(locate(/obj/item/weapon/paddle) in got, "paddle missing")
		var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin/newskin = arrived.wear_id
		require(istype(newskin) && abs(newskin.reagents.get_reagent_amount("water") - 25) < 0.1, "waterskin holds [istype(newskin) ? newskin.reagents.get_reagent_amount("water") : "nothing"]")
		var/obj/item/weapon/book/newmaster = arrived.r_hand
		require(istype(newmaster) && newmaster.research_chapters == chapters && newmaster.name == "Stone Age master book", "master book lost its chapters")
		var/obj/item/weapon/storage/backpack/pack_basket/newbasket = arrived.back
		require(istype(newbasket) && newbasket.contents.len == 3, "basket came back holding [istype(newbasket) ? newbasket.contents.len : "nothing"]")
		var/obj/item/stack/material/bone/newbones = locate() in newbasket.contents
		var/obj/item/stack/ore/iron/newore = locate() in newbasket.contents
		require(newbones && newbones.amount == 7 && newore && newore.amount == 4, "stacks in the basket changed")
		var/obj/item/weapon/storage/backpack/pack_basket/newinner = locate() in newbasket.contents
		var/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin/newskin2 = newinner ? locate() in newinner.contents : null
		require(newskin2 && abs(newskin2.reagents.get_reagent_amount("water") - 10) < 0.1, "basket in the basket lost its waterskin")
		// A loaded gun travels loaded: links to what it holds are rebuilt.
		var/obj/item/weapon/gun/projectile/pistol/glock17/loadedgun = new(T)
		if (!loadedgun.ammo_magazine)
			loadedgun.ammo_magazine = new /obj/item/ammo_magazine/glock17(loadedgun)
		var/rounds_in = region_travel_ammo_count(loadedgun.ammo_magazine)
		var/obj/item/weapon/gun/projectile/pistol/glock17/gunback = region_travel_make_worn(region_travel_worn_kind(loadedgun), 1, D2)
		require(istype(gunback) && gunback.ammo_magazine && (gunback.ammo_magazine in gunback.contents) && region_travel_ammo_count(gunback.ammo_magazine) == rounds_in, "loaded gun came back without its magazine or rounds")
		var/count_mags = 0
		for (var/obj/item/ammo_magazine/M in gunback.contents)
			count_mags++
		require(count_mags == 1, "gun came back with [count_mags] magazines")
		// An attached accessory comes back attached, and can be taken off again.
		var/obj/item/clothing/under/leaves_skirt/long/skirt = new(T)
		var/obj/item/clothing/accessory/armband/band = new(skirt)
		skirt.accessories += band
		band.has_suit = skirt
		var/obj/item/clothing/under/leaves_skirt/long/skirtback = region_travel_make_worn(region_travel_worn_kind(skirt), 1, D2)
		require(istype(skirtback) && skirtback.accessories.len == 1, "skirt came back with [istype(skirtback) ? skirtback.accessories.len : "no"] accessories")
		var/obj/item/clothing/accessory/armband/bandback = skirtback.accessories[1]
		require(istype(bandback) && bandback.loc == skirtback && bandback.has_suit == skirtback && (/obj/item/clothing/proc/removetie_verb in skirtback.verbs), "armband came back unattached")
		// Large numbers keep every digit; temporary bookkeeping stays behind.
		var/obj/item/weapon/paddle/marked = new(T)
		marked.value = 123456789
		marked.abandonment_index = 77
		var/obj/item/weapon/paddle/markedback = region_travel_make_worn(region_travel_worn_kind(marked), 1, D2)
		require(markedback.value == 123456789 && !markedback.abandonment_index, "paddle came back worth [markedback.value], index [markedback.abandonment_index]")
		// A field of the wrong class is skipped, not a failed arrival.
		var/obj/item/weapon/paddle/odd = region_travel_make_generic("item:[json_encode(list("t" = "/obj/item/weapon/paddle", "v" = list("gender" = "x", "force" = "heavy", "name" = "odd paddle")))]", D2)
		require(istype(odd) && odd.name == "odd paddle" && isnum(odd.force), "odd record broke the build")
		// Nothing holding a creature, and no grab, ever travels.
		var/mob/living/simple_animal/mouse/stowaway = new(skin2)
		require(isnull(region_travel_generic_kind(inner)), "a bag holding a creature would travel")
		qdel(stowaway)
		// Ship decks and chests take the same items.
		require(sea_crossing_item_entry(paddle) && region_travel_worn_valid(sea_crossing_item_entry(paddle)[1], 1), "paddle would not ride a deck")
		var/list/forged = list("t" = "/obj/item/weapon/paddle", "v" = list("loc" = 1))
		require(!region_travel_generic_record("item:[json_encode(forged)]"), "record setting loc accepted")
		forged = list("t" = "/obj/item/weapon/grab")
		require(!region_travel_generic_record("item:[json_encode(forged)]"), "grab record accepted")
		forged = list("t" = "/obj/structure/closet")
		require(!region_travel_generic_record("item:[json_encode(forged)]"), "structure record accepted")
		forged = list("t" = "/obj/item/weapon/paddle", "r" = list(list("not_a_reagent", 5)))
		require(!region_travel_generic_record("item:[json_encode(forged)]"), "unknown reagent accepted")
		pass("whole_items", list("kinds" = kinds, "bytes" = length(json_encode(VP))))

		mark("ship_cargo")
		// A ship's deck carries animals, the dead and structures (ship_crossing_cargo.dm).
		var/turf/D3 = locate(40, 40, 1)
		var/mob/living/simple_animal/goat/nanny = new(T)
		nanny.name = "Nanny"
		nanny.real_name = "Nanny"
		nanny.health = max(1, nanny.maxHealth - 7)
		var/list/goat_entry = sea_crossing_cargo_entry(nanny)
		require(islist(goat_entry) && goat_entry[1] == "g" && sea_crossing_cargo_valid(goat_entry), "goat would not ride a deck: [goat_entry]")
		var/mob/living/simple_animal/goat/nanny_back = sea_crossing_cargo_build(goat_entry, D3)
		require(istype(nanny_back) && nanny_back.name == "Nanny" && nanny_back.health == nanny.health && nanny_back.stat != DEAD, "goat came back as [nanny_back ? "[nanny_back.name] [nanny_back.health]/[nanny_back.stat]" : "nothing"], sent [nanny.health]")
		var/mob/living/simple_animal/chicken/hen = new(T)
		hen.death()
		var/list/hen_entry = sea_crossing_cargo_entry(hen)
		require(islist(hen_entry), "dead hen would not ride a deck: [hen_entry]")
		var/mob/living/simple_animal/chicken/hen_back = sea_crossing_cargo_build(hen_entry, D3)
		require(istype(hen_back) && hen_back.stat == DEAD, "dead hen came back alive or not at all")
		var/obj/structure/reagent_dispensers/largebarrel/cask = new(T)
		cask.reagents.clear_reagents()
		cask.reagents.add_reagent("water", 240)
		var/list/cask_entry = sea_crossing_cargo_entry(cask)
		require(islist(cask_entry), "barrel would not ride a deck: [cask_entry]")
		var/obj/structure/reagent_dispensers/largebarrel/cask_back = sea_crossing_cargo_build(cask_entry, D3)
		require(istype(cask_back) && abs(cask_back.reagents.get_reagent_amount("water") - 240) < 0.1 && cask_back.reagents.total_volume < 240.1, "barrel came back holding [istype(cask_back) ? cask_back.reagents.total_volume : "nothing"]")
		var/obj/structure/props/barrel/prop = new(T)
		require(islist(sea_crossing_cargo_entry(prop)), "prop barrel would not ride a deck")
		var/mob/living/human/sailor = new(T)
		sailor.persistence_restored = TRUE
		sailor.fully_replace_character_name(sailor.real_name, "Drowned Sailor")
		var/obj/item/clothing/under/leaves_skirt/au_naturel/shroud = new(T)
		sailor.equip_to_slot_or_del(shroud, slot_w_uniform)
		sailor.death()
		var/list/body_entry = sea_crossing_body_entry(sailor)
		require(islist(body_entry) && body_entry[1] == "b" && sea_crossing_body_valid(body_entry), "body would not ride a deck: [body_entry]")
		var/mob/living/human/sailor_back = sea_crossing_body_build(body_entry, D3)
		require(istype(sailor_back) && sailor_back.stat == DEAD && sailor_back.real_name == "Drowned Sailor" && istype(sailor_back.w_uniform, /obj/item/clothing/under/leaves_skirt/au_naturel), "body came back as [sailor_back ? "[sailor_back.real_name] stat [sailor_back.stat] uniform [sailor_back.w_uniform]" : "nothing"]")
		// A whole deck record with all of them passes its own check.
		var/list/deck = list("v" = 1, "name" = "Probe", "dir" = NORTH, "from" = list(1100, 500, 1), "papers" = "", "helm" = "/obj/structure/hull_tiller",
			"tiles" = list(list(0, 0, list(list("c", "/obj/covers/repairedfloor", NORTH, 50), goat_entry, cask_entry)), list(0, 1, list(list("c", "/obj/covers/repairedfloor", NORTH, 50), body_entry, hen_entry))))
		require(sea_crossing_record_ok(deck), "deck record with cargo refused")
		// Refused: an animal somebody plays, a forged helm or vehicle as cargo,
		// a structure as a worn item, a body with a bad gender.
		nanny.ckey = "carryprobegoat"
		require(istext(sea_crossing_cargo_entry(nanny)), "a played animal would ride as cargo")
		nanny.ckey = null
		require(!sea_crossing_cargo_valid(list("g", "item:[json_encode(list("t" = "/obj/structure/hull_tiller"))]")), "helm accepted as cargo")
		// Carts and small boats go whole (region_travel_generic_cargo_type_ok);
		// frame vehicle parts never do.
		require(sea_crossing_cargo_valid(list("g", "item:[json_encode(list("t" = "/obj/structure/vehicle/raft"))]")), "raft refused as cargo")
		require(!sea_crossing_cargo_valid(list("g", "item:[json_encode(list("t" = "/obj/structure/vehicleparts/frame"))]")), "vehicle frame accepted as cargo")
		require(!region_travel_generic_record(cask_entry[2]), "barrel accepted as a worn item")
		require(!sea_crossing_cargo_valid(list("g", "item:[json_encode(list("t" = "/obj/item/weapon/paddle", "c" = list(list("t" = "/obj/structure/props/barrel"))))]")), "structure accepted inside an item")
		// Admin and map structures never come from a record, nor a barrel past any real size.
		for (var/forged_cargo in list("/obj/structure/npc_vendor", "/obj/structure/animalspawner", "/obj/structure/money_printer", "/obj/structure/docking_port"))
			require(!sea_crossing_cargo_valid(list("g", "item:[json_encode(list("t" = forged_cargo))]")), "[forged_cargo] accepted as cargo")
		require(!sea_crossing_cargo_valid(list("g", "item:[json_encode(list("t" = "/obj/structure/reagent_dispensers/largebarrel", "r" = list(list("water", 9000), list("water", 9000))))]")), "a barrel of 18000 units accepted")
		// A failed crossing puts back the animals and dead that waited, so a
		// rebuild of her record makes none of them again.
		require(sea_crossing_entry_mob(goat_entry) && sea_crossing_entry_mob(hen_entry) && sea_crossing_entry_mob(body_entry) && !sea_crossing_entry_mob(cask_entry), "deck creature entries not told apart")
		var/turf/D4 = locate(46, 44, 1)
		sea_crossing_wreck(deck, D4, TRUE)
		require(!(locate(/mob) in D4) && (locate(/obj/structure/reagent_dispensers/largebarrel) in D4), "a wreck without creatures still made one, or lost the barrel")
		// A structure that puts its contents down as it is deleted leaves no copy.
		var/obj/structure/display_case/case = new(D4)
		var/obj/item/weapon/paddle/shown = new(case)
		sea_crossing_empty(case, D4)
		qdel(case)
		require(QDELETED(shown) && !(locate(/obj/item/weapon/paddle) in D4), "a display case left its contents behind")
		var/list/bad_body = list("b", body_entry[2].Copy())
		bad_body[2]["gender"] = "x"
		require(!sea_crossing_body_valid(bad_body), "forged body accepted")
		pass("ship_cargo", list("goat_bytes" = length(goat_entry[2]), "cask_bytes" = length(cask_entry[2]), "body_bytes" = length(json_encode(body_entry))))
		mark("recipe_knowledge")
		// The rebuild above hands ownership to the rebuilt body; give the
		// sender its own owner again so the knowledge payload can decode.
		H.persistence_owner_ckey = "carryprobeknowledge"
		H.known_recipe_nodes = list("basic_tools", "primitive_construction")
		H.recipe_knowledge_initialized = TRUE
		var/obj/item/weapon/book/node_book/manual = create_node_book(T, "basic_tools")
		require(manual && region_travel_item_kind(manual) == "node:basic_tools", "manual kind missing")
		var/list/book_payload = region_travel_decode(H.region_travel_payload(list("l_hand" = manual)))
		require(book_payload && book_payload["v"] == 2, "knowledge payload not version 2")
		var/mob/living/human/reader = region_travel_build(book_payload, D)
		require(reader.recipe_knowledge_initialized && reader.known_recipe_nodes.len == 2 && ("basic_tools" in reader.known_recipe_nodes), "travel lost character knowledge")
		var/obj/item/weapon/book/node_book/rebuilt_manual = reader.l_hand
		require(istype(rebuilt_manual) && rebuilt_manual.node_id == "basic_tools", "travel lost manual ID")
		H.persistence_owner_ckey = "carryprobescholar"
		H.scholarship = list("engineering" = 30.5, "mathematics" = 15)
		H.stats["crafting"] = list(160, 160)
		H.skill_mastery = list(skill_mastery_key("engineering", 150), skill_mastery_key("military", "school"))
		var/list/scholar_payload = region_travel_decode(H.region_travel_payload(list()))
		require(scholar_payload && scholar_payload["v"] == 3, "scholarship payload not version 3")
		var/mob/living/human/scholar = region_travel_build(scholar_payload, D)
		require(scholar.scholar_level("engineering") == 30.5 && scholar.scholar_level("mathematics") == 15 && scholar.known_recipe_nodes.len == 2, "travel lost scholarship")
		require(length(scholar.skill_mastery) == 2 && (skill_mastery_key("engineering", 150) in scholar.skill_mastery) && (skill_mastery_key("military", "school") in scholar.skill_mastery), "travel lost paid mastery milestones")
		var/old_persistence = map.persistence
		var/old_recipe_books = map.recipe_books
		var/old_book_research = map.book_research
		map.persistence = TRUE
		map.recipe_books = TRUE
		map.book_research = TRUE
		require(!scholar.note_skill_mastery("crafting") && scholar.scholar_level("engineering") == 30.5, "first skill use after travel paid the old milestone again")
		require(!scholar.note_martial_mastery(8), "first martial use paid the old mastery again")
		scholar.stats["crafting"] = list(200, 200)
		require(scholar.note_skill_mastery("crafting") == 8 && scholar.scholar_level("engineering") == 38.5, "a new milestone did not pay normally after travel")
		map.persistence = old_persistence
		map.recipe_books = old_recipe_books
		map.book_research = old_book_research
		var/list/duplicate_mastery = scholar_payload.Copy()
		var/milestone = skill_mastery_key("engineering", 150)
		duplicate_mastery["skill_mastery"] = list(milestone, milestone)
		require(!region_travel_decode(json_encode(duplicate_mastery)), "duplicate mastery record was accepted")
		duplicate_mastery["skill_mastery"] = list("mastery:engineering:999")
		require(!region_travel_decode(json_encode(duplicate_mastery)), "unknown mastery record was accepted")
		duplicate_mastery["skill_mastery"] = list()
		duplicate_mastery["skill_mastery"][milestone] = "hidden value"
		require(!region_travel_decode(json_encode(duplicate_mastery)), "associative mastery record was accepted")
		scholar_payload["scholarship"] = list("engineering" = 500)
		require(!region_travel_decode(json_encode(scholar_payload)), "out-of-range scholarship accepted")
		H.scholarship = null
		H.skill_mastery = null
		book_payload["v"] = 99
		require(!region_travel_decode(json_encode(book_payload)), "future payload accepted")
		book_payload["v"] = 1
		require(!region_travel_decode(json_encode(book_payload)), "knowledge downgraded to v1")
		book_payload["v"] = 2
		book_payload["known_recipe_nodes"] = list("not_a_real_node")
		require(!region_travel_decode(json_encode(book_payload)), "unknown node accepted")
		book_payload["known_recipe_nodes"] = list("basic_tools", "basic_tools")
		require(!region_travel_decode(json_encode(book_payload)), "duplicate knowledge accepted")
		book_payload["known_recipe_nodes"] = list("basic_tools" = "hidden payload")
		require(!region_travel_decode(json_encode(book_payload)), "associative knowledge accepted")
		book_payload["known_recipe_nodes"] = list()
		book_payload["recipe_knowledge_initialized"] = 2
		require(!region_travel_decode(json_encode(book_payload)), "invalid initialized marker accepted")
		book_payload["recipe_knowledge_initialized"] = FALSE
		require(region_travel_decode(json_encode(book_payload)), "valid empty uninitialized knowledge rejected")
		book_payload["items"] = list()
		book_payload -= "known_recipe_nodes"
		book_payload -= "recipe_knowledge_initialized"
		book_payload["v"] = 1
		var/list/legacy_payload = region_travel_decode(json_encode(book_payload))
		require(legacy_payload, "legacy v1 refused")
		var/mob/living/human/legacy_reader = region_travel_build(legacy_payload, D)
		require(!legacy_reader.recipe_knowledge_initialized && !length(legacy_reader.known_recipe_nodes), "legacy migration marker changed")
		require(!region_travel_item_path("node:not_a_real_node", 1) && !region_travel_item_path("node:basic_tools", 2), "malformed manual admitted")
		pass("recipe_knowledge")
		mark("manual cover")
		manual_cover(locate(35, 35, 1))
		mark("book illustrations")
		book_illustrations(locate(38,38,1))

	catch (var/exception/e)
		failure = "[e.name] ([e.file]:[e.line])"
		failed_phase = phase
	var/list/result = list("passed" = isnull(failure), "failure" = failure, "failed_phase" = failed_phase, "checks" = checks, "wall_ds" = world.timeofday - started_tod)
	text2file(json_encode(result), "result.json")
	world.log << (failure ? "FAIL: region carry probe: [failure]" : "PASS: region carry probe")
	sleep(5)
	del(world)
