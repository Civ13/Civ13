// The Gatling gun (docs/gatling-gun.md).
//
// A hand-cranked battery gun of six barrels on a wheeled field carriage, the
// first machine gun before the Maxim. It fires .45-70 Government from a
// gravity-fed magazine of forty rounds that sits on top of the breech, filled
// by hand. It is crewed like the other emplaced guns: stand behind the crank
// and click where to fire. It throws more lead than any rifle team but less
// steadily than a Maxim.
//
// Forged at the anvil from steel (guns, from 1873); Rifling research, with its
// magazine.

/obj/item/weapon/gun/projectile/automatic/stationary/gatling
	name = "Gatling gun"
	desc = "Six rifle barrels turned by a hand crank, on a wheeled field carriage. A forty-round magazine of .45-70 sits on top and feeds by gravity as the crank turns."
	icon = 'icons/obj/guns/gatling.dmi'
	icon_state = "gatling"
	base_icon = "gatling"
	caliber = "a4570"
	fire_sound = 'sound/weapons/guns/fire/Maxim.ogg'
	magazine_type = /obj/item/ammo_magazine/gatling
	good_mags = list(/obj/item/ammo_magazine/gatling)
	ammo_type = /obj/item/ammo_casing/a4570
	max_shells = 40
	firemodes = list(
		list(name = "cranking", burst=1, burst_delay=3, fire_delay=3, accuracy=list(1))
		)
	recoil = 10
	accuracy = 2
	hardness = 40
	vehicle_weight = 60

/obj/item/ammo_magazine/gatling
	name = "Gatling magazine"
	desc = "A tall tin feed magazine of forty .45-70 cartridges for a Gatling gun. Fill it by hand with .45-70 rounds."
	icon = 'icons/obj/guns/gatling.dmi'
	icon_state = "gatling_mag"
	item_state = "gatling_mag"
	item_icons = list(
		slot_l_hand_str = 'icons/obj/guns/gatling.dmi',
		slot_r_hand_str = 'icons/obj/guns/gatling.dmi',
		)
	item_state_slots = list(
		slot_l_hand_str = "gatling_mag_l",
		slot_r_hand_str = "gatling_mag_r",
		)
	mag_type = MAGAZINE
	caliber = "a4570"
	w_class = ITEM_SIZE_NORMAL
	slot_flags = SLOT_BELT
	ammo_type = /obj/item/ammo_casing/a4570
	max_ammo = 40
	initial_ammo = 0
	multiple_sprites = FALSE

/obj/item/ammo_magazine/gatling/filled
	initial_ammo = 40

// An empty magazine keeps its name and its caliber: it only ever takes .45-70.
/obj/item/ammo_magazine/gatling/update_icon()
	..()
	caliber = initial(caliber)
	name = initial(name)
	icon_state = initial(icon_state)
