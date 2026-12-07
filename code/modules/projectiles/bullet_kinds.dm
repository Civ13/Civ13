// Bullet kinds (Val 2026-12-06, armour matchups plan). Every round that checks
// "gun" armour says what kind of round it is, so ballistic armour families can
// treat a soft lead ball, a load of shot, a pistol round, an intermediate or
// full-power rifle round, a heavy round or a fragment differently. Calibre
// still sets damage and penetration; AP and HP loads still apply on top.
// tests/bullet_kinds checks that every gun-armour bullet has a kind.

/obj/item/projectile/var/bullet_kind = null

/// The kind of round this is for ballistic armour, or null when it is not a bullet.
/obj/item/projectile/proc/get_bullet_kind()
	return bullet_kind

/obj/item/projectile/bullet
	bullet_kind = BULLET_RIFLE
/obj/item/projectile/bullet/pistol
	bullet_kind = BULLET_PISTOL
/obj/item/projectile/bullet/pellet
	bullet_kind = BULLET_SHOT
/obj/item/projectile/bullet/pellet/fragment
	bullet_kind = BULLET_FRAGMENT
/obj/item/projectile/bullet/shotgun
	bullet_kind = BULLET_SHOT
/// A shotgun slug is one soft lead lump, like a ball.
/obj/item/projectile/bullet/shotgun/slug
	bullet_kind = BULLET_BALL

// Muzzle-loaders: soft round balls and scattershot.
/obj/item/projectile/bullet/rifle/musketball
	bullet_kind = BULLET_BALL
/obj/item/projectile/bullet/rifle/musketball_pistol
	bullet_kind = BULLET_BALL
/obj/item/projectile/bullet/rifle/stoneball
	bullet_kind = BULLET_BALL
/obj/item/projectile/bullet/rifle/blunderbuss
	bullet_kind = BULLET_SHOT

// Pistol cartridges fired from rifles and carbines.
/obj/item/projectile/bullet/rifle/a357
	bullet_kind = BULLET_PISTOL
/obj/item/projectile/bullet/rifle/a44
	bullet_kind = BULLET_PISTOL
/obj/item/projectile/bullet/rifle/a44magnum
	bullet_kind = BULLET_PISTOL
/obj/item/projectile/bullet/rifle/a765x25
	bullet_kind = BULLET_PISTOL

// Intermediate cartridges.
/obj/item/projectile/bullet/rifle/a762x39
	bullet_kind = BULLET_INTERMEDIATE
/obj/item/projectile/bullet/rifle/a545x39
	bullet_kind = BULLET_INTERMEDIATE
/obj/item/projectile/bullet/rifle/a556x45
	bullet_kind = BULLET_INTERMEDIATE
/obj/item/projectile/bullet/rifle/a58x42
	bullet_kind = BULLET_INTERMEDIATE
/obj/item/projectile/bullet/rifle/a762x33
	bullet_kind = BULLET_INTERMEDIATE
/obj/item/projectile/bullet/rifle/a9x39
	bullet_kind = BULLET_INTERMEDIATE
/obj/item/projectile/bullet/pistol/a792x33
	bullet_kind = BULLET_INTERMEDIATE

// Heavy machine gun, anti-materiel and anti-tank rifle rounds.
/obj/item/projectile/bullet/rifle/a127
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a145
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a145_ap
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a15115
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a15115_ap
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a15115_aphe
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a50cal
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a50cal_ap
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a50cal_he
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a792x94
	bullet_kind = BULLET_HEAVY
/obj/item/projectile/bullet/rifle/a792x94_ap
	bullet_kind = BULLET_HEAVY
