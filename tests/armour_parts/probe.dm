// Armour parts (armour_parts.dm) on a synthetic 6x4x1 world.
/obj/map_metadata/armour_parts_fixture/New()
	return
/proc/parts_check(condition, message)
	if(!condition)
		text2file("FAIL: [message]", "armour_parts_result.txt")
		del(world)
		sleep(1)
/world
	hub = ""
	hub_password = ""
	maxx = 6
	maxy = 4
	maxz = 1
	fps = 20
	turf = /turf
/world/Topic(T, addr, master, key)
	return "Armour parts fixture has no remote operations."
/world/Error(exception/e, datum/e_src)
	world.log << "Runtime error: [e] on [e.file]:[e.line]"
	text2file("FAIL: runtime [e] on [e.file]:[e.line]", "armour_parts_result.txt")
	del(world)
	sleep(1)
/world/New()
	generate_gameid()
	if(config)
		config.webhook_can_fire = FALSE
		config.ToRban = FALSE
	GLOB.all_observable_events = list()
	GLOB.moved_event = new /decl/observ/moved
	GLOB.dir_set_event = new /decl/observ/dir_set
	GLOB.name_set_event = new /decl/observ/name_set
	GLOB.stat_set_event = new /decl/observ/stat_set
	makeDatumRefLists()
	map = new /obj/map_metadata/armour_parts_fixture
	map.ID = MAP_NOMADS_CONTINENTAL
	season = "SUMMER"
	var/area/caribbean/nomads/semiarid/base = locate(/area/caribbean/nomads/semiarid)
	if(!base) base = new /area/caribbean/nomads/semiarid
	for(var/turf/T in world)
		ChangeArea(T, base)
		T.ChangeTurf(/turf/floor/dirt, FALSE, FALSE)

	// Craft needs: leather lamellar from leather lames, metal from any metal lames, both laced.
	var/list/leather_need = craft_needs_for(/obj/item/clothing/suit/armor/samurai)
	parts_check(leather_need && leather_need["lacing"] == 2 && leather_need["inputs"]["/obj/item/armor_part/lames/leather"] == 3, "leather samurai armour takes 3 leather lame sets and 2 lacing")
	var/list/metal_need = craft_needs_for(/obj/item/clothing/suit/armor/medieval/varangian)
	parts_check(metal_need && metal_need["lacing"] == 2 && metal_need["inputs"]["/obj/item/armor_part/lames/metal"] == 4, "varangian lamellar takes 4 metal lame sets and 2 lacing")
	var/list/lames_need = craft_needs_for(/obj/item/armor_part/lames/leather)
	parts_check(lames_need && ("knife" in lames_need["tools"]) && lames_need["water"] == 10, "leather lames need a knife and water")
	parts_check(craft_needs_for(/obj/item/clothing/suit/storage/jacket/bonearmor)["lacing"] == 2, "bone armour is laced")

	// The lacing need: met by sinew, rope or twine in reach, paid from that pile.
	var/turf/T = locate(3,2,1)
	var/mob/living/human/H = new(T)
	H.setStat("crafting", 100)
	var/obj/item/stack/material/leather/hide = new(H)
	hide.amount = 5
	H.l_hand = hide
	var/datum/stack_recipe/R = new("leather samurai armor", /obj/item/clothing/suit/armor/samurai, 1)
	var/obj/item/armor_part/lames/leather/l1 = new(T)
	var/obj/item/armor_part/lames/leather/l2 = new(T)
	var/obj/item/armor_part/lames/leather/l3 = new(T)
	l1.maker_quality = 1.2
	l2.maker_quality = 1.2
	l3.maker_quality = 1.2
	l3.masterwork = TRUE
	var/refusal = craft_needs_refusal(H, R, 1, hide)
	parts_check(refusal && findtext(refusal, "lacing"), "without lacing the craft is refused for lacing ([refusal])")
	var/obj/item/stack/sinew/cord = new(T)
	cord.amount = 3
	parts_check(!craft_needs_refusal(H, R, 1, hide), "three lame sets and sinew in reach meet the needs ([craft_needs_refusal(H, R, 1, hide)])")
	var/list/paid = list()
	craft_needs_pay(H, R, 1, hide, null, paid)
	parts_check(cord.amount == 1, "lacing pays 2 sinew (left [cord.amount])")
	parts_check(QDELETED(l1) && QDELETED(l2) && QDELETED(l3), "the lame sets are used up")
	parts_check(paid.len == 3 && paid[1][1] == /obj/item/armor_part/lames/leather && paid[1][2] == 1.2, "each used set is recorded with its maker quality")

	// The suit laced from them: an assembly of the parts, tier from the lames.
	var/obj/item/clothing/suit/armor/samurai/suit = new(T)
	apply_crafted_quality(H, suit, paid)
	armour_parts_crafted(suit, paid)
	parts_check(suit.maker_quality >= 1.1 && suit.masterwork && suit.crafted_by == H.real_name, "the suit carries its lames' quality and masterwork ([suit.maker_quality])")
	parts_check(suit.armor_tier == ARMOR_TIER_LACED, "leather lames make laced-tier lamellar")
	var/obj/item/clothing/suit/armor/samurai/warrior/steel_suit = new(T)
	armour_parts_crafted(steel_suit, list(list(/obj/item/armor_part/lames/metal/steel, 1, 0), list(/obj/item/armor_part/lames/metal/steel, 1, 0)))
	parts_check(steel_suit.armor_tier == ARMOR_TIER_STEEL && steel_suit.armor_value(HIT_CUT) == 74, "steel lames make steel lamellar (cut [steel_suit.armor_value(HIT_CUT)])")
	var/obj/item/clothing/suit/armor/samurai/warrior/mixed_suit = new(T)
	armour_parts_crafted(mixed_suit, list(list(/obj/item/armor_part/lames/metal/steel, 1, 0), list(/obj/item/armor_part/lames/metal/bronze, 1, 0)))
	parts_check(mixed_suit.armor_tier == ARMOR_TIER_BRONZE, "mixed lames make the weakest tier")
	var/obj/item/clothing/suit/armor/medieval/chainmail/mail = new(T)
	parts_check(!armour_parts_crafted(mail, list(list(/obj/item/armor_part/lames/metal/steel, 1, 0))) && mail.armor_tier == ARMOR_TIER_IRON, "only lamellar takes a tier from lames")
	var/obj/item/clothing/suit/armor/samurai/plain = new(T)
	apply_crafted_quality(H, plain, list())
	parts_check(plain.crafted_by == H.real_name && !plain.masterwork, "without parts the maker's roll applies")

	// The anvil forges lames, no longer whole lamellar suits.
	var/found_lames = 0
	for (var/name in anvil_recipes)
		var/list/row = anvil_recipes[name]
		parts_check(row[9] != /obj/item/clothing/suit/armor/samurai/warrior && row[9] != /obj/item/clothing/suit/armor/medieval/varangian && row[9] != /obj/item/clothing/suit/armor/ancient/bronze_lamellar, "[name]: lamellar suits are laced by hand, not forged")
		if (ispath(row[9], /obj/item/armor_part/lames/metal) && row[2] == "armour parts")
			found_lames++
	parts_check(found_lames == 3, "the anvil forges bronze, iron and steel lames ([found_lames])")

	// Mail: riveted by hand from rings and rivets with a hammer; tier from the rings.
	var/list/mail_need = craft_needs_for(/obj/item/clothing/suit/armor/medieval/chainmail)
	parts_check(mail_need && ("hammer" in mail_need["tools"]) && mail_need["inputs"]["/obj/item/armor_part/rings"] == 3 && mail_need["inputs"]["/obj/item/armor_part/rivets"] == 1, "chainmail takes 3 bundles of rings, rivets and a hammer")
	parts_check(craft_needs_for(/obj/item/clothing/head/helmet/medieval/coif)["inputs"]["/obj/item/armor_part/rings"] == 3, "a coif is riveted from rings")
	var/obj/item/clothing/suit/armor/medieval/hauberk/steel_mail = new(T)
	parts_check(armour_parts_crafted(steel_mail, list(list(/obj/item/armor_part/rings/steel, 1, 0), list(/obj/item/armor_part/rivets/iron, 1, 0))) && steel_mail.armor_tier == ARMOR_TIER_STEEL, "steel rings make steel mail")
	var/obj/item/clothing/suit/armor/medieval/hauberk/mixed_mail = new(T)
	armour_parts_crafted(mixed_mail, list(list(/obj/item/armor_part/rings/steel, 1, 0), list(/obj/item/armor_part/rings/iron, 1, 0)))
	parts_check(mixed_mail.armor_tier == ARMOR_TIER_IRON, "mixed rings make the weakest tier")
	var/found_rings = 0
	var/found_rivets = 0
	for (var/name in anvil_recipes)
		var/list/row = anvil_recipes[name]
		parts_check(row[9] != /obj/item/clothing/suit/armor/medieval/chainmail && row[9] != /obj/item/clothing/suit/armor/medieval/hauberk && row[9] != /obj/item/clothing/head/helmet/medieval/coif, "[name]: mail is riveted by hand, not forged whole")
		if (ispath(row[9], /obj/item/armor_part/rings))
			found_rings++
		if (ispath(row[9], /obj/item/armor_part/rivets))
			found_rivets++
	parts_check(found_rings == 2 && found_rivets == 3, "the anvil forges iron and steel rings and three kinds of rivets ([found_rings], [found_rivets])")

	// Assembled designs: gambeson (padding + stuffing), coat of plates and brigandine (lames riveted in).
	var/list/gambeson_need = craft_needs_for(/obj/item/clothing/suit/armor/gambeson)
	parts_check(gambeson_need && gambeson_need["inputs"]["/obj/item/stack/material/wool"] == 4, "a gambeson is stuffed with 4 wool")
	parts_check(/obj/item/stack/material/cotton in craft_need_alternates[/obj/item/stack/material/wool], "cotton stuffs a gambeson too")
	var/list/brig_need = craft_needs_for(/obj/item/clothing/suit/armor/brigandine)
	parts_check(brig_need && ("hammer" in brig_need["tools"]) && brig_need["inputs"]["/obj/item/armor_part/lames/metal"] == 5 && brig_need["inputs"]["/obj/item/armor_part/rivets"] == 3, "a brigandine takes 5 lame sets, 3 rivets and a hammer")
	var/obj/item/clothing/suit/armor/coat_of_plates/coat = new(T)
	parts_check(armour_parts_crafted(coat, list(list(/obj/item/armor_part/lames/metal/steel, 1, 0), list(/obj/item/armor_part/rivets/iron, 1, 0))) && coat.armor_tier == ARMOR_TIER_STEEL, "steel lames make a steel coat of plates")
	var/obj/item/clothing/suit/armor/gambeson/quilt = new(T)
	parts_check(quilt.armor_value(HIT_BLUNT) > quilt.armor_value(HIT_PIERCE), "a gambeson stops blows better than points")
	var/obj/item/clothing/suit/armor/brigandine/brig = new(T)
	parts_check(brig.slowdown < 1.5 && brig.armor_value(HIT_PIERCE) == 85, "a brigandine is steel plate, lighter than full plate (pierce [brig.armor_value(HIT_PIERCE)])")

	// Stone-age armour joins the families.
	var/obj/item/clothing/wood = new /obj/item/clothing/suit/woodarmor(T)
	var/obj/item/clothing/bone = new /obj/item/clothing/suit/storage/jacket/bonearmor(T)
	var/obj/item/clothing/pipe = new /obj/item/clothing/suit/hairbonearmor(T)
	parts_check(wood.armor_value(HIT_CUT) == 36 && wood.armor_value("arrow") == 39, "wood slat armour is hide-tier lamellar")
	parts_check(bone.armor_value(HIT_CUT) == 48 && bone.armor_value("arrow") == 52, "bone armour is chitin-tier lamellar")
	parts_check(pipe.armor_value(HIT_BLUNT) == 39 && pipe.armor_value(HIT_CUT) == 30, "hair-pipe armour is hide-tier padding")

	// Re-lacing: one binding gives back part of a worn lamellar suit's condition, up to three quarters.
	var/obj/item/clothing/suit/armor/samurai/worn = new(T)
	worn.maxhealth = 100
	worn.health = 20
	var/obj/item/stack/sinew/lace = new(T)
	lace.amount = 3
	parts_check(worn.can_relace(lace), "worn samurai armour can be re-laced with sinew")
	parts_check(worn.commit_relace(lace, null) == 30 && worn.health == 50 && lace.amount == 2, "one lacing gives back 30 condition for 1 sinew ([worn.health], left [lace.amount])")
	worn.commit_relace(lace, null)
	parts_check(worn.health == 75 && lace.amount == 1, "re-lacing stops at three quarters ([worn.health])")
	parts_check(!worn.can_relace(lace) && !worn.commit_relace(lace, null) && lace.amount == 1, "re-lacing past three quarters is refused and costs nothing")
	var/obj/item/clothing/suit/armor/gambeson/padded = new(T)
	padded.maxhealth = 100
	padded.health = 20
	parts_check(!padded.can_relace(lace), "padded armour is not re-laced")

	// Fitting new parts by hand goes past the lacing cap, up to full.
	parts_check(worn.refit_part_kind() == /obj/item/armor_part/lames, "lamellar takes new lames")
	var/obj/item/armor_part/lames/leather/new_lames = new(T)
	var/obj/item/armor_part/lames/metal/iron/iron_lames = new(T)
	parts_check(worn.refit_part_refusal(iron_lames), "a leather suit refuses metal lames")
	parts_check(!worn.refit_part_refusal(new_lames), "and takes leather lames")
	var/gain = worn.commit_refit(new_lames, list(lace), H)
	parts_check(gain > 0 && worn.health == 100 && QDELETED(new_lames) && lace.amount == 0, "new lames and a binding make a worn suit whole ([worn.health])")
	var/obj/item/clothing/accessory/armor/chainmail/worn_mail = new(T)
	worn_mail.maxhealth = 100
	worn_mail.health = 10
	parts_check(worn_mail.refit_part_kind() == /obj/item/armor_part/rings, "mail takes new rings")
	var/obj/item/armor_part/rings/iron/rings = new(T)
	var/obj/item/armor_part/rivets/iron/rivets = new(H)
	parts_check(istext(worn_mail.refit_extras(H)), "fitting rings needs a hammer")
	var/obj/item/weapon/hammer/hammer = new(H)
	parts_check(islist(worn_mail.refit_extras(H)), "with rivets and a hammer it can be done")
	worn_mail.commit_refit(rings, worn_mail.refit_extras(H), H)
	parts_check(worn_mail.health > 10 && QDELETED(rings) && QDELETED(rivets) && !QDELETED(hammer), "new rings and rivets mend mail; the hammer is kept ([worn_mail.health])")
	var/obj/item/clothing/suit/armor/brigandine/worn_brig = new(T)
	worn_brig.maxhealth = 60
	worn_brig.health = 10
	parts_check(worn_brig.refit_part_kind() == /obj/item/armor_part/lames, "a brigandine takes new lames")
	parts_check(worn_brig.refit_part_refusal(iron_lames), "a steel brigandine refuses iron lames")
	var/obj/item/clothing/suit/armor/medieval/breastplate_probe = new /obj/item/clothing/suit/armor/coat_of_plates(T)
	parts_check(breastplate_probe.refit_part_kind() == /obj/item/armor_part/lames, "a coat of plates takes new lames")
	parts_check(!padded.refit_part_kind(), "padded armour takes no plates or rings")

	text2file("PASS: lamellar laced from lames, mail riveted from rings, assembled designs, re-lacing, new parts by hand", "armour_parts_result.txt")
	del(world)
