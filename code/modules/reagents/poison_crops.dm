// Farmed poison plants.
//
// Picking a wild poison patch (poisons.dm) sometimes also gives a few seeds.
// Hemlock, wolfsbane, nightshade, foxglove, strychnos and castor then grow in ploughed,
// watered soil like any field crop, in the same climates as the wild patches,
// and the harvest is the same picked part (stems, roots, berries, bark).
// Death caps grow from spores like other mushrooms: indoors or underground,
// without watering. Anyone may sow and harvest; preparing the poison is still
// for Discord-verified accounts only (poison_prep_allowed()).
// Poison seeds never drop from ordinary wild bushes, so the wild patches stay
// the only first source.

#define POISON_PATCH_SEED_CHANCE 30 // percent of picks that also give seeds
#define POISON_PATCH_SEEDS 2

/////////////////////////////// Seeds from wild patches ///////////////////////////////

/obj/structure/wild/flowers/wild_herb/poison
	var/seed_type = null

/obj/structure/wild/flowers/wild_herb/poison/hemlock
	seed_type = /obj/item/stack/farming/seeds/hemlock

/obj/structure/wild/flowers/wild_herb/poison/aconite
	seed_type = /obj/item/stack/farming/seeds/wolfsbane

/obj/structure/wild/flowers/wild_herb/poison/nightshade
	seed_type = /obj/item/stack/farming/seeds/nightshade

/obj/structure/wild/flowers/wild_herb/poison/foxglove
	seed_type = /obj/item/stack/farming/seeds/foxglove

/obj/structure/wild/flowers/wild_herb/poison/death_cap
	seed_type = /obj/item/stack/farming/seeds/deathcap

/obj/structure/wild/flowers/wild_herb/poison/strychnos
	seed_type = /obj/item/stack/farming/seeds/strychnos

/obj/structure/wild/flowers/wild_herb/poison/castor
	seed_type = /obj/item/stack/farming/seeds/castor

/obj/structure/wild/flowers/wild_herb/poison/finish_pick(mob/user)
	. = ..()
	if (!. || !seed_type || !prob(POISON_PATCH_SEED_CHANCE))
		return
	var/obj/item/stack/farming/seeds/S = new seed_type(get_turf(user), POISON_PATCH_SEEDS)
	user.put_in_hands(S)
	to_chat(user, SPAN_NOTICE("A few [S.name] come away with it."))

/// Seed types of the farmed poison plants, which wild bushes never drop.
/proc/poison_seed_types()
	return list(
		/obj/item/stack/farming/seeds/hemlock,
		/obj/item/stack/farming/seeds/wolfsbane,
		/obj/item/stack/farming/seeds/nightshade,
		/obj/item/stack/farming/seeds/foxglove,
		/obj/item/stack/farming/seeds/deathcap,
		/obj/item/stack/farming/seeds/strychnos,
		/obj/item/stack/farming/seeds/castor)

/////////////////////////////// Seeds ///////////////////////////////

/obj/item/stack/farming/seeds/hemlock
	name = "hemlock seeds"
	desc = "Small ridged hemlock seeds. Every part of the grown plant is deadly."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "hemlockseeds"
	plant = "hemlock"
	biomes = list("temperate", "taiga")
	seasons = list("SPRING", "SUMMER", "FALL", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/wolfsbane
	name = "wolfsbane seeds"
	desc = "Black, angular wolfsbane seeds. The grown root is deadly."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "aconiteseeds"
	plant = "wolfsbane"
	biomes = list("temperate", "taiga", "tundra")
	seasons = list("SPRING", "SUMMER", "FALL", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/nightshade
	name = "nightshade seeds"
	desc = "Tiny pale nightshade seeds. The grown berries are poisonous."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "nightshadeseeds"
	plant = "nightshade"
	biomes = list("temperate", "semiarid")
	seasons = list("SPRING", "SUMMER", "FALL", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/foxglove
	name = "foxglove seeds"
	desc = "Dust-fine reddish foxglove seeds. The grown plant is poisonous."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "foxgloveseeds"
	plant = "foxglove"
	biomes = list("temperate")
	seasons = list("SPRING", "SUMMER", "FALL", "Wet Season", "Dry Season")

/obj/item/stack/farming/seeds/strychnos
	name = "strychnos seeds"
	desc = "Flat grey strychnos seeds, like buttons. The grown vine's bark is poisonous."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "strychnosseeds"
	plant = "strychnos"
	biomes = list("jungle")

/obj/item/stack/farming/seeds/castor
	name = "castor seeds"
	desc = "Mottled castor beans kept for sowing. They are deadly poisonous."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "castorseeds"
	plant = "castor"
	biomes = list("semiarid", "savanna", "jungle", "desert")

// Spores, like other mushroom spores, grow indoors and underground.
/obj/item/stack/farming/seeds/deathcap
	parent_type = /obj/item/stack/farming/seeds/mushroom
	name = "death cap spores"
	desc = "A white spore print taken from a death cap. The grown mushrooms are deadly."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "death_capseeds"
	plant = "deathcap"
	biomes = list("temperate", "taiga")

/////////////////////////////// Crops ///////////////////////////////

/obj/structure/farming/plant/hemlock
	name = "hemlock"
	desc = "A hemlock plant."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "hemlock-grow1"
	plant = "hemlock"
	stack = "medical/wild_herb/poison/hemlock"
	biomes = list("temperate", "taiga")
	seasons = list("SPRING", "SUMMER", "FALL", "Wet Season", "Dry Season")
	max_water = 60

/obj/structure/farming/plant/wolfsbane
	name = "wolfsbane"
	desc = "A wolfsbane plant."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "aconite-grow1"
	plant = "wolfsbane"
	sprite_plant = "aconite"
	stack = "medical/wild_herb/poison/aconite"
	biomes = list("temperate", "taiga", "tundra")
	seasons = list("SPRING", "SUMMER", "FALL", "Wet Season", "Dry Season")
	max_water = 60

/obj/structure/farming/plant/nightshade
	name = "nightshade"
	desc = "A deadly nightshade plant."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "nightshade-grow1"
	plant = "nightshade"
	stack = "medical/wild_herb/poison/nightshade"
	biomes = list("temperate", "semiarid")
	seasons = list("SPRING", "SUMMER", "FALL", "Wet Season", "Dry Season")
	max_water = 50

/obj/structure/farming/plant/foxglove
	name = "foxglove"
	desc = "A foxglove plant."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "foxglove-grow1"
	plant = "foxglove"
	stack = "medical/wild_herb/poison/foxglove"
	biomes = list("temperate")
	seasons = list("SPRING", "SUMMER", "FALL", "Wet Season", "Dry Season")
	max_water = 50

/obj/structure/farming/plant/strychnos
	name = "strychnos"
	desc = "A strychnos vine climbing a stake."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "strychnos-grow1"
	plant = "strychnos"
	stack = "medical/wild_herb/poison/strychnos"
	biomes = list("jungle")
	max_water = 80

/obj/structure/farming/plant/castor
	name = "castor oil plant"
	desc = "A castor oil plant."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "castor-grow1"
	plant = "castor"
	stack = "medical/wild_herb/poison/castor"
	biomes = list("semiarid", "savanna", "jungle", "desert")
	max_water = 50

// A mushroom by ancestry, so it shares the indoor growth and no-water rules.
/obj/structure/farming/plant/deathcap
	parent_type = /obj/structure/farming/plant/mushroom
	name = "death cap"
	desc = "A cluster of death caps. Can be grown inside and underground."
	icon = 'icons/farming/poison_plants.dmi'
	icon_state = "death_cap-grow1"
	plant = "deathcap"
	sprite_plant = "death_cap"
	stack = "medical/wild_herb/poison/death_cap"
	biomes = list("temperate", "taiga")

#undef POISON_PATCH_SEED_CHANCE
#undef POISON_PATCH_SEEDS
