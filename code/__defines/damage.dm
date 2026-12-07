//ranged
#define DAMAGE_LOW 48
#define DAMAGE_MEDIUM 55
#define DAMAGE_MEDIUM_HIGH 60
#define DAMAGE_HIGH 80
#define DAMAGE_VERY_HIGH 100
#define DAMAGE_OH_GOD 200
//melee
#define WEAPON_FORCE_HARMLESS	3
#define WEAPON_FORCE_WEAK		7
#define WEAPON_FORCE_NORMAL	  10
#define WEAPON_FORCE_PAINFUL	15
#define WEAPON_FORCE_DANGEROUS   20
#define WEAPON_FORCE_ROBUST	  26
#define WEAPON_FORCE_LETHAL	  51

// Kinds of melee hit (code/game/objects/hit_kinds.dm). Armor resists each
// kind with the same-named armor key, or its "melee" value when it has none.
#define HIT_CUT "cut"
#define HIT_PIERCE "pierce"
#define HIT_BLUNT "blunt"
/// Weapon attack styles (atk_mode on swords, knives, bayonets, polearms; attack_styles.dm).
#define SLASH 1
#define STAB 2
#define BASH 3
/// Bullet kinds (code/modules/projectiles/bullet_kinds.dm): what a round is,
/// which ballistic armour families treat differently. Calibre still sets
/// penetration; the kind only says how much a given armour counts against it.
#define BULLET_BALL "ball"
#define BULLET_SHOT "shot"
#define BULLET_PISTOL "pistol"
#define BULLET_INTERMEDIATE "intermediate"
#define BULLET_RIFLE "rifle"
#define BULLET_HEAVY "heavy"
#define BULLET_FRAGMENT "fragment"
/// Ballistic armour families (code/game/objects/ballistic_families.dm).
#define BALLISTIC_SOFT "soft"
#define BALLISTIC_HARD "hard"
#define BALLISTIC_CERAMIC "ceramic"
/// Armor families (code/game/objects/armor_families.dm): how a piece is built
/// decides which kinds of hit it resists well.
#define ARMOR_FAMILY_PADDED "padded"
#define ARMOR_FAMILY_LEATHER "leather"
#define ARMOR_FAMILY_LAMELLAR "lamellar"
#define ARMOR_FAMILY_MAIL "mail"
#define ARMOR_FAMILY_PLATE "plate"
/// Material tiers: the base protection a family's multipliers scale.
#define ARMOR_TIER_HIDE 30
#define ARMOR_TIER_LACED 35
#define ARMOR_TIER_CHITIN 40
#define ARMOR_TIER_BRONZE 45
#define ARMOR_TIER_IRON 55
#define ARMOR_TIER_STEEL 65

/// Weapon roles against armor (docs/melee-hit-kinds.md).
/// A thrust finds the gaps in mail and lamellar: extra armor penetration.
#define ARMOR_GAP_PENETRATION 10
/// A blow wears armor this many times faster than a cut or thrust.
#define ARMOR_BLUNT_WEAR 3
/// A blow fully stopped by armor still bruises for this share of its force.
#define ARMOR_BRUISE_SHARE 0.25

var/global_damage_modifier = 1