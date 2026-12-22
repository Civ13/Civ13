// Extraction secure pouch: what goes in, and what a death, a crash or a second
// attempt can do to it, through a real account on the raid level.
/proc/extraction_pouch_probe(obj/map_metadata/extraction_survival/M)
	var/mob/living/human/H = new(locate(3,3,1))
	M.test_owners[H] = "pouchowner"
	equipment_assert(M.admit(H) && (/mob/living/human/proc/extraction_secure_pouch in H.verbs), "pouch owner admitted with the pouch verb")
	var/datum/extraction_session/S = H.extraction_session
	H.forceMove(get_turf(S.house))
	var/obj/item/extraction_valuable/phone/phone = new(H.loc)
	phone.extraction_found_in_raid = TRUE
	equipment_assert(!M.pouch_store(H, phone), "an item on the floor can't go in the pouch")
	H.put_in_hands(phone)
	equipment_assert(M.save_home(S) && M.pouch_store(H, phone) && QDELETED(phone), "a phone goes in at home")
	var/id = S.profile["pouch"][1]["id"]
	for (var/list/entry in S.profile["stash"]) equipment_assert(entry["id"] != id, "the phone is no longer in the stash")
	var/obj/item/weapon/gun/projectile/pistol/m9beretta/gun = locate() in H.loc
	if (!gun) gun = new(H.loc)
	H.put_in_hands(gun)
	equipment_assert(!M.pouch_store(H, gun) && !QDELETED(gun), "a gun doesn't fit")
	H.drop_from_inventory(gun)
	var/obj/item/weapon/storage/backpack/bag = new(H.loc)
	H.put_in_hands(bag)
	equipment_assert(!M.pouch_store(H, bag), "a bag doesn't fit")
	H.drop_from_inventory(bag)
	qdel(bag)
	// Into a raid, where the mark of an earlier raid is cleared.
	equipment_assert(M.save_home(S) && M.deploy(H) && S.profile["state"] == "raid" && !S.profile["pouch"][1]["equipment"]["nodes"][1]["found_in_raid"], "the pouch goes on the raid and an old find loses its mark")
	var/obj/item/stack/money/modern/usd20/notes = new(H.loc, 3, FALSE)
	notes.amount = 3
	M.codec.set_raid_provenance(notes, TRUE)
	M.track_loot(notes)
	H.put_in_hands(notes)
	equipment_assert(M.pouch_store(H, notes) && QDELETED(notes) && S.profile["pouch"].len == 2 && S.profile["pouch"][2]["equipment"]["nodes"][1]["found_in_raid"], "raid money goes in and keeps its mark while its owner lives")
	var/obj/item/extraction_valuable/radio/radio = new(H.loc)
	H.put_in_hands(radio)
	equipment_assert(!M.pouch_store(H, radio) && !QDELETED(radio), "a full pouch takes nothing more")
	var/obj/item/extraction_valuable/phone/again = M.pouch_retrieve(H, id)
	equipment_assert(istype(again) && again.extraction_item_id == id && get_turf(again) == get_turf(H) && S.profile["pouch"].len == 1 && M.raid_items[again], "the phone comes out once, into the raid")
	equipment_assert(!M.pouch_retrieve(H, id), "it can't come out twice")
	radio.extraction_insurance_token = md5("insured")
	equipment_assert(!M.pouch_store(H, radio), "an insured item is refused")
	// Death: the phone in hand is lost, the money in the pouch is kept without its mark.
	var/sequence = S.profile["raid_sequence"]
	equipment_assert(S.forfeit(sequence) && S.profile["state"] == "home" && S.profile["pouch"].len == 1 && !S.profile["pouch"][1]["equipment"]["nodes"][1]["found_in_raid"], "death keeps the pouch and clears the mark")
	equipment_assert(M.release(S, FALSE) && !(/mob/living/human/proc/extraction_secure_pouch in H.verbs), "pouch fixture releases its account")
	qdel(H)
	// A crash mid-raid reopens the account at home with the same pouch.
	var/list/P = M.accounts.store.load_profile("pouchowner")
	P["state"] = "raid"
	equipment_assert(M.accounts.store.commit_profile("pouchowner", P), "an unfinished raid is on record")
	H = new(locate(3,3,1))
	M.test_owners[H] = "pouchowner"
	equipment_assert(M.admit(H), "the account reopens after a crash")
	S = H.extraction_session
	H.forceMove(get_turf(S.house))
	equipment_assert(S.profile["pouch"].len == 1, "the pouch is still there")
	var/obj/item/stack/money/kept = M.pouch_retrieve(H, S.profile["pouch"][1]["id"])
	equipment_assert(istype(kept) && kept.amount == 3 && !length(S.profile["pouch"]) && M.save_home(S), "three notes come out at home and stay in the stash")
	var/found = 0
	for (var/list/entry in S.profile["stash"])
		if (entry["id"] == kept.extraction_item_id) found++
	equipment_assert(found == 1, "the notes are in the stash exactly once")
	var/list/copied = S.copy_profile()
	copied["pouch"] = list(copied["stash"][1])
	equipment_assert(!islist(M.accounts.store.recovery_ids(copied)), "one item can't be in the stash and the pouch")
	equipment_assert(extraction_pouch_size(S.profile) == 2 && extraction_pouch_size(list("level" = 2, "rooms" = list("pouch" = 2))) == 6, "upgrades add two spaces each")
	equipment_assert(M.release(S), "pouch owner leaves")
	M.round_participants -= "pouchowner"
	qdel(H)
