// What Boarding Operatives carry and what waits for them in their boat
// (raider_boat.dm). Everything but the scuttling charge is ordinary kit of the
// age: pressure suits, breaching charges, a machine pistol each.

/// Returns the frequency the raiders' own headsets are set to.
/proc/raider_channel()
	return "Raiders"

// Their own channel, which no crew headset carries. It also hears the crew's
// common channel, so raiders know what the station is saying.
/obj/item/weapon/radio/walkietalkie/headset/crew/raiders
	name = "unmarked headset"
	desc = "A radio headset with no markings. Start a message with ; to talk on its own channel. It also hears the common channel of a station's crew."

/obj/item/weapon/radio/walkietalkie/headset/crew/raiders/New()
	..()
	channels = list(freq)
	freq = raider_channel()
	multifreqlist = list(freq)

/// Dresses H as a raider in whatever slots are free: work clothes, boots, headset and a key to the boat. Raiders speak the crew's language.
/proc/raider_dress(mob/living/human/H)
	if (!H.w_uniform)
		H.equip_to_slot_or_del(new /obj/item/clothing/under/combat(H), slot_w_uniform)
	if (!H.shoes)
		H.equip_to_slot_or_del(new /obj/item/clothing/shoes/combat(H), slot_shoes)
	var/obj/item/headset = new /obj/item/weapon/radio/walkietalkie/headset/crew/raiders(get_turf(H))
	if (!H.equip_to_slot_if_possible(headset, slot_l_ear, FALSE, TRUE) && !H.equip_to_slot_if_possible(headset, slot_r_ear, FALSE, TRUE))
		H.put_in_hands(headset)
	var/obj/item/key = new /obj/item/boat_key(get_turf(H))
	if (!H.equip_to_slot_if_possible(key, slot_l_store, FALSE, TRUE) && !H.equip_to_slot_if_possible(key, slot_r_store, FALSE, TRUE))
		H.put_in_hands(key)
	H.add_language("English", FALSE)
	for (var/datum/language/english/E in H.languages)
		H.default_language = E
	H.setStat("crafting", STAT_MEDIUM_HIGH)
	H.setStat("machinegun", STAT_MEDIUM_HIGH)
	H.setStat("pistol", STAT_MEDIUM_HIGH)

// ---------------------------------------------------------------- lockers

// One to a raider: a suit for the way over and armour for inside.
/obj/structure/closet/dive_locker/raider
	name = "suit locker"
	desc = "A steel locker with one raider's pressure suit, armour and weapon."

/obj/structure/closet/dive_locker/raider/on_runtime_spawn()
	..()
	new /obj/item/clothing/suit/pressure_suit(src)
	new /obj/item/clothing/head/pressure_helmet(src)
	new /obj/item/pressure_tank(src)
	new /obj/item/clothing/shoes/magboots(src)
	new /obj/item/clothing/accessory/armor/nomads/pcarrierblack(src)
	new /obj/item/weapon/gun/projectile/submachinegun/p90(src)
	for (var/i in 1 to 3)
		new /obj/item/ammo_magazine/p90(src)

/obj/structure/closet/dive_locker/raider_arms
	name = "arms locker"
	desc = "A steel locker with spare magazines and grenades."

/obj/structure/closet/dive_locker/raider_arms/on_runtime_spawn()
	..()
	for (var/i in 1 to 5)
		new /obj/item/ammo_magazine/p90(src)
	for (var/i in 1 to 3)
		new /obj/item/weapon/grenade/smokebomb(src)
		new /obj/item/weapon/grenade/flashbang(src)
		new /obj/item/weapon/handcuffs(src)

/obj/structure/closet/crate/raider_breaching
	name = "breaching crate"
	desc = "A crate of breaching charges for doors and windows, and plastic explosive for walls."

/obj/structure/closet/crate/raider_breaching/on_runtime_spawn()
	..()
	for (var/i in 1 to 4)
		new /obj/item/weapon/breaching_charge/filled(src)
	for (var/i in 1 to 2)
		new /obj/item/weapon/plastique/c4(src)

/obj/structure/closet/crate/raider_tools
	name = "tool crate"
	desc = "A crate of tools for cutting through a hull wall and for wiring round a charge's lock, and a stethoscope for listening to a safe's dial."

/obj/structure/closet/crate/raider_tools/on_runtime_spawn()
	..()
	for (var/i in 1 to 2)
		new /obj/item/weapon/storage/toolbox/mechanical(src)
		new /obj/item/weapon/screwdriver(src)
	new /obj/item/clothing/accessory/stethoscope(src)
	new /obj/item/stack/cable_coil(src)
	new /obj/item/flashlight(src)
	new /obj/item/pressure_suit_patch(src)

/obj/structure/closet/crate/raider_medical
	name = "medical crate"
	desc = "A crate with the raiders' medical kits."

/obj/structure/closet/crate/raider_medical/on_runtime_spawn()
	..()
	new /obj/item/weapon/storage/firstaid/combat(src)
	new /obj/item/weapon/storage/firstaid/adv(src)
	new /obj/item/weapon/storage/firstaid/adv(src)
