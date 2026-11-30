// The 40mm anti-aircraft gun (Bofors pattern, 1943).
//
// A crewed emplacement that throws 40mm flak at aircraft. It loads 4-round
// clips and fires like the other emplaced guns: the gunner sits behind it and
// clicks where to shoot, usually a plane's shadow. Its flak is heavy enough to
// reach a plane at cruise height, and an anti-aircraft round crossing a plane's
// shadow is far likelier to hit than an ordinary round (aircraft_damage.dm).
// Forged at the anvil; Self-Loading Firearms research, with its clips.

/obj/item/weapon/gun/projectile/automatic/stationary/autocannon/bofors
	vehicle_weight = 150
	name = "40mm anti-aircraft gun"
	desc = "A 40mm automatic gun on a cruciform mount, its long barrel cocked at the sky. It fires 4-round clips of flak that can reach aircraft at cruise height."
	icon = 'icons/obj/guns/aa_gun.dmi'
	icon_state = "bofors"
	base_icon = "bofors"
	caliber = "a40"
	fire_sound = 'sound/weapons/guns/fire/30mm.ogg'
	magazine_type = /obj/item/ammo_magazine/a40mm_flak
	good_mags = list(/obj/item/ammo_magazine/a40mm_flak)
	ammo_type = /obj/item/ammo_casing/a40mm_flak
	firemodes = list(
		list(name = "flak", burst=1, burst_delay=4, accuracy=list(2)),
		)

/obj/item/ammo_magazine/a40mm_flak
	name = "40mm flak clip"
	desc = "A clip of four 40mm anti-aircraft rounds for a 40mm anti-aircraft gun."
	icon_state = "maximbelt"
	mag_type = MAGAZINE
	caliber = "a40"
	w_class = ITEM_SIZE_LARGE
	ammo_type = /obj/item/ammo_casing/a40mm_flak
	max_ammo = 4
	multiple_sprites = TRUE

/obj/item/ammo_casing/a40mm_flak
	name = "40mm flak round"
	desc = "A 40mm high-explosive anti-aircraft round."
	icon_state = "huge-bullet"
	spent_icon = "huge-casing"
	weight = 1
	projectile_type = /obj/item/projectile/shell/autocannon/a40_flak
	caliber = "a40"
	value = 3

/obj/item/projectile/shell/autocannon/a40_flak
	atype = "AP"
	heavy_armor_penetration = 10
	caliber = 40
	damage = 100
	anti_aircraft = TRUE
