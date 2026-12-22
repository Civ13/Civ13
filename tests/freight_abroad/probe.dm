// Freight to other lands (naval/freight_abroad.dm): a bale sealed at one land's
// depot, its deposit, the crossing as an ordinary carried item, delivery at a
// depot and by hand, the receipt, and every way it can end.
/world
	hub = ""
	hub_password = ""
	maxx = 40
	maxy = 12
	maxz = 1
	turf = /turf
	area = /area
	visibility = 0

/world/OpenPort(port)
	if (port == "none")
		return ..()
	return FALSE

/obj/map_metadata/haul_probe/New()
	return

/mob/living/human/haul_probe/New()
	return
/mob/living/human/haul_probe/update_icons()
	return
// No body to redraw: hands are plain fields.
/mob/living/human/haul_probe/put_in_hands(obj/item/W)
	if (!l_hand)
		l_hand = W
	else if (!r_hand)
		r_hand = W
	else
		W.forceMove(get_turf(src))
		return FALSE
	W.forceMove(src)
	return TRUE

var/haul_failures = 0
var/haul_runtime = FALSE

/proc/haul_check(condition, label)
	if (!condition)
		haul_failures++
	world.log << "[condition ? "PASS" : "FAIL"]: [label]"

/world/Error(exception/e)
	haul_runtime = TRUE
	world.log << "runtime error [e] [e.file]:[e.line]"

/proc/haul_person(char_name, faction, turf/T)
	var/mob/living/human/haul_probe/H = new(T)
	H.real_name = char_name
	H.name = char_name
	H.civilization = faction
	return H

/proc/haul_drop(mob/living/human/H)
	for (var/obj/item/I in list(H.l_hand, H.r_hand))
		H.transfer_held_item_to(I, locate(38, 10, 1))
		qdel(I)

// Puts a stack of coins in the active hand.
/proc/haul_coins(mob/living/human/H, path, amount)
	var/obj/item/stack/S = new path(H, amount)
	S.amount = amount
	if (H.hand)
		H.l_hand = S
	else
		H.r_hand = S
	return S

/proc/haul_crate(turf/T)
	var/obj/structure/closet/crate/C = new(T)
	for (var/atom/movable/A in C.contents)
		qdel(A)
	var/obj/item/stack/material/iron/iron = new(C, 40)
	iron.amount = 40
	var/obj/item/weapon/wrench/W = new(C)
	W.name = "Ann's wrench"
	return C

// What a traveller's crossing does to a carried item: record, JSON, rebuild.
/proc/haul_cross(obj/item/I, turf/T)
	var/list/entry = region_travel_worn_entry(I)
	if (!entry)
		return null
	entry = json_decode(json_encode(entry))
	if (!region_travel_worn_valid(entry[1], entry[2]))
		return null
	qdel(I)
	return region_travel_make_worn(entry[1], entry[2], T)

/proc/haul_count(turf/center, path)
	. = 0
	for (var/obj/item/I in range(1, center))
		if (istype(I, path))
			var/obj/item/stack/S = I
			. += istype(S) ? S.amount : 1

/proc/haul_run()
	for (var/turf/T in block(locate(1, 1, 1), locate(40, 12, 1)))
		T.ChangeTurf(/turf/floor/grass, FALSE, FALSE)
	shard_group.enabled = TRUE
	shard_group.region = "gaia"
	shard_group.peers = list("europe" = list("name" = "Europe", "state" = "UP"), "gaia" = list("name" = "Gaia", "state" = "UP"), "yard" = list("name" = "Rail yard", "state" = "UP"))
	land_stages = list("gaia" = list("colonies" = list()), "europe" = list("colonies" = list()))
	var/obj/structure/berth/quay/depot/A = new(locate(10, 6, 1)) // in Gaia
	A.harbour = "Mill Yard"
	var/obj/structure/berth/quay/depot/B = new(locate(30, 6, 1)) // in Europe
	B.harbour = "Bay Town"
	var/mob/living/human/haul_probe/ann = haul_person("Ann O'Dell", "Reds", locate(10, 5, 1))
	var/mob/living/human/haul_probe/bob = haul_person("Bob Hale", "Blues", locate(11, 5, 1))
	var/mob/living/human/haul_probe/cat = haul_person("Cat Stone", "Greens", locate(31, 5, 1))
	var/silver = /obj/item/stack/money/silvercoin
	haul_check(freight_abroad_lands().len == 1 && ("europe" in freight_abroad_lands()), "goods are sent to the group's other lands only")
	haul_check(freight_addressed_to("greens", cat) && freight_addressed_to("cat  stone", cat) && freight_addressed_to("Ann O&#39;Dell", ann) && !freight_addressed_to("Greens", bob) && !freight_addressed_to("", cat) && !freight_addressed_to("none", bob), "an address is a person's name or their faction's, however it was typed")

	// ---- Offering ----
	var/obj/structure/closet/crate/box = haul_crate(locate(10, 7, 1))
	haul_coins(ann, silver, 30)
	var/obj/item/pay = ann.get_active_hand()
	var/list/goods = A.goods_to_send(ann)
	haul_check(goods.len == 2 && !freight_bale_refusal(goods), "a closed crate's goods make a bale")
	box.locked = TRUE
	haul_check(!A.goods_to_send(ann).len, "a locked crate is left alone")
	box.locked = FALSE
	haul_check(!A.offer_abroad(ann, goods, pay, "yard", "Greens", "silver_coin", 20, 7) && findtext(A.freight_refusal, "cannot be sent"), "a world that is not a land takes none")
	haul_check(!A.offer_abroad(ann, goods, pay, "europe", "  ", "silver_coin", 20, 7) && findtext(A.freight_refusal, "address"), "a bale needs an address")
	haul_check(!A.offer_abroad(ann, goods, pay, "europe", "Greens", "silver_coin", 501, 7) && !A.offer_abroad(ann, goods, pay, "europe", "Greens", "iron", 5, 7) && !A.offer_abroad(ann, goods, pay, "europe", "Greens", "silver_coin", 5, 90), "a deposit is a bounded number of coins, for a listed time")
	haul_check(box.contents.len == 2 && pay.loc == ann && !A.contents.len, "a refused offer moves nothing")
	var/obj/item/heavy = new /obj/item/weapon/wrench(box)
	heavy.w_class = 40
	haul_check(findtext(freight_bale_refusal(A.goods_to_send(ann)), "more than one person"), "a bale is one person's load")
	qdel(heavy)
	A.owner_party = party_train_party_of(cat)
	A.welcome = BERTH_WELCOME_OWNERS
	haul_check(!A.offer_abroad(ann, goods, pay, "europe", "Greens", "silver_coin", 20, 7), "a depot kept to its owners refuses others' goods")
	A.owner_party = null
	A.welcome = BERTH_WELCOME_EVERYONE
	var/obj/craft_contract/abroad/C = A.offer_abroad(ann, goods, pay, "europe", "Greens", "silver_coin", 20, 7)
	haul_check(C && C.bale() && !box.contents.len && !ann.get_active_hand() && C.bale().goods().len == 2 && C.pay_named == "30 [pay.name]", "goods and pay are sealed in the bale ([A.freight_refusal])")
	haul_check(findtext(C.describe(), "Greens, Europe") && findtext(C.describe(), "20 silver coins") && !A.contracts().len && A.abroad_contracts().len == 1, "the board lists its terms apart from its own land's freight")
	haul_check(A.takedown_refusal(ann), "the depot stays up while it holds a bale")

	// ---- Taking ----
	haul_check(!C.take(bob) && findtext(C.last_refusal, "20 silver coins"), "without the deposit nobody takes it")
	haul_coins(bob, /obj/item/stack/money/coppercoin, 50)
	haul_check(!C.take(bob), "other coins are not the deposit")
	haul_drop(bob)
	var/obj/item/stack/purse = haul_coins(bob, silver, 25)
	haul_check(C.take(bob) && purse.amount == 5 && C.deposit_stack().amount == 20 && C.state == CONTRACT_TAKEN && C.days_left() == 7, "the deposit is counted out and the bale handed over")
	var/obj/item/freight_bale/bale = (locate(/obj/item/freight_bale) in bob)
	haul_check(bale && !C.bale() && !C.claim_deposit(ann) && !C.withdraw(ann), "the sender can neither take the bale back nor keep the deposit yet")

	// ---- Brought back untouched ----
	haul_check(A.hand_in_bale(bob, bale) && C.state == CONTRACT_OPEN && C.bale() == bale && !C.deposit_stack() && !bale.delivered && bale.pay_holder(), "a bale brought back whole is on offer again and the deposit returned")
	haul_drop(bob)
	haul_coins(bob, silver, 20)
	haul_check(C.take(bob) && C.deposit_stack().amount == 20 && !istype(bob.get_active_hand(), silver), "a whole stack may be the deposit")
	bale = locate(/obj/item/freight_bale) in bob

	// ---- The crossing ----
	var/code = bale.seal_code
	bob.l_hand = null
	bob.r_hand = null
	shard_group.region = "europe"
	bob.forceMove(locate(29, 5, 1))
	bale = haul_cross(bale, bob.loc)
	bob.put_in_hands(bale)
	var/obj/item/stack/material/iron/iron = locate() in bale
	var/obj/item/weapon/wrench/wrench = locate() in bale
	haul_check(bale && bale.seal_code == code && bale.address == "Greens" && !bale.delivered && bale.goods().len == 2 && iron && iron.amount == 40 && wrench && wrench.name == "Ann's wrench" && findtext(bale.pay_text(), "30 "), "the bale crosses with its goods, pay, label and seal")

	// ---- Delivered at a depot ----
	haul_check(B.hand_in_bale(bob, bale) && bale.loc == B && bale.delivered && !bale.pay_holder(), "a depot of that land takes the bale in ([B.freight_refusal])")
	var/obj/item/weapon/paper/freight_receipt/R = locate() in bob
	var/obj/item/stack/earned = locate(silver) in bob
	haul_check(earned && earned.amount == 30 && R && R.seal_code == code && findtext(R.info, "Bay Town") && findtext(R.info, "Mill Yard"), "the haulier is paid there and holds a signed receipt")
	haul_check(!B.hand_in_bale(bob, bale) && B.bales_waiting(cat).len == 1 && !B.bales_waiting(bob).len && findtext(B.takedown_refusal(cat), "waiting"), "it waits for the faction it is addressed to")
	haul_check(pigeon_post_letter(R), "a homing pigeon can carry the receipt")

	// ---- The receipt ----
	bob.l_hand = null
	bob.r_hand = null
	R = haul_cross(R, locate(9, 5, 1))
	shard_group.region = "gaia"
	haul_check(istype(R) && R.seal_code == code, "the receipt crosses as signed")
	ann.put_in_hands(R)
	haul_check(!A.hand_in_receipt(bob) && B.hand_in_receipt(ann) == FALSE && findtext(B.freight_refusal, "Mill Yard"), "it settles only where the bale left from")
	R.seal_code = "forged"
	haul_check(!A.hand_in_receipt(ann) && C.state == CONTRACT_TAKEN, "a receipt with another seal settles nothing")
	R.seal_code = code
	haul_check(A.hand_in_receipt(ann) && QDELETED(C) && QDELETED(R) && (locate(silver) in ann) && !A.abroad_contracts().len, "whoever hands in the receipt is given the deposit")
	haul_drop(ann)

	// ---- By hand, to the person ----
	var/obj/item/weapon/hammer/gift = new(ann)
	ann.r_hand = null
	ann.l_hand = null
	if (ann.hand)
		ann.r_hand = gift
	else
		ann.l_hand = gift
	C = A.offer_abroad(ann, A.goods_to_send(ann), null, "europe", "Cat Stone", null, 0, 3)
	haul_check(C && C.pay_named == "nothing" && C.deposit_text() == "none" && C.take(bob), "a held item may go unpaid and without a deposit ([A.freight_refusal])")
	bale = locate(/obj/item/freight_bale) in bob
	haul_check(!bale.hand_to(ann, bob), "it is handed only to the person on the label")
	bob.forceMove(locate(30, 5, 1))
	haul_check(bale.hand_to(cat, bob) && (locate(/obj/item/weapon/paper/freight_receipt) in bob) && bale.delivered && (locate(/obj/item/freight_bale) in cat), "the addressee takes it and signs")
	var/turf/opened = get_turf(cat)
	bale.open_by(cat)
	haul_check(QDELETED(bale) && gift.loc == opened, "and unpacks the same goods")
	C.due = world.realtime - 10000
	haul_check(C.overdue() && !C.claim_deposit(bob) && C.claim_deposit(ann) && QDELETED(C), "when the time is up only the sender strikes it off")

	// ---- A broken seal ----
	haul_drop(ann)
	haul_drop(bob)
	box = haul_crate(locate(10, 7, 1))
	haul_coins(ann, silver, 10)
	C = A.offer_abroad(ann, A.goods_to_send(ann), ann.get_active_hand(), "europe", "Greens", "gold_coin", 5, 3)
	haul_coins(bob, /obj/item/stack/money/goldcoin, 5)
	C.take(bob)
	bale = locate(/obj/item/freight_bale) in bob
	bale.unpack(locate(20, 3, 1))
	haul_check(QDELETED(bale) && haul_count(locate(20, 3, 1), silver) == 10 && haul_count(locate(20, 3, 1), /obj/item/stack/material/iron) == 40, "a thief gets the goods and the pay")
	C.due = world.realtime - 10000
	haul_check(C.claim_deposit(ann) && (locate(/obj/item/stack/money/goldcoin) in ann), "and the sender keeps the deposit")

	// ---- Withdrawn, and a depot destroyed ----
	haul_drop(ann)
	box = haul_crate(locate(10, 7, 1))
	C = A.offer_abroad(ann, A.goods_to_send(ann), null, "europe", "Greens", null, 0, 3)
	ann.forceMove(locate(15, 3, 1))
	haul_check(C && !C.withdraw(bob) && C.withdraw(ann) && haul_count(locate(15, 3, 1), /obj/item/stack/material/iron) == 40, "a bale nobody took is taken back and unpacked")
	ann.forceMove(locate(10, 5, 1))
	box = haul_crate(locate(10, 7, 1))
	C = A.offer_abroad(ann, A.goods_to_send(ann), null, "europe", "Greens", null, 0, 3)
	var/turf/stood = get_turf(A)
	qdel(A)
	haul_check(QDELETED(C) && haul_count(stood, /obj/item/stack/material/iron) == 40, "a destroyed depot leaves the goods on the ground")
	stood = get_turf(B)
	qdel(B)
	haul_check(locate(/obj/item/freight_bale) in stood, "and the bales waiting at it")

/world/New()
	OpenPort("none")
	try
		GLOB.all_observable_events = list()
		GLOB.moved_event = new
		GLOB.dir_set_event = new
		GLOB.destroyed_event = new
		movementMachine = new
		map = new /obj/map_metadata/haul_probe
		haul_run()
	catch (var/exception/e)
		haul_check(FALSE, "exception [e] [e.file]:[e.line]")
	text2file(json_encode(list("commit" = world.params["tested_commit"], "failures" = haul_failures, "runtime_error" = haul_runtime, "byond_version" = world.byond_version, "byond_build" = world.byond_build)), "result.json")
	del(world)
