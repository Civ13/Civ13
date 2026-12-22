// Hunger Games loot: what the arena's crates hold, drawn anew every round.
//
// A table is a list of list(weight, item paths). Drawing takes the entry out,
// so a kind does not come up again until its whole table has been drawn: the
// Cornucopia is different every round but never twelve times the same sword.

// Things in each food crate of the Cornucopia.
#define ARENA_FOOD_PER_CRATE 6

/// Returns the loot tables by name.
/proc/arena_loot_tables()
	return list(
		"weapons" = list(
			list(4, list(/obj/item/weapon/material/sword/longsword)),
			list(4, list(/obj/item/weapon/material/sword/broadsword)),
			list(4, list(/obj/item/weapon/material/sword/armingsword)),
			list(3, list(/obj/item/weapon/material/sword/rapier)),
			list(3, list(/obj/item/weapon/material/sword/spadroon)),
			list(3, list(/obj/item/weapon/material/sword/sabre)),
			list(3, list(/obj/item/weapon/material/sword/saif)),
			list(3, list(/obj/item/weapon/material/sword/kukri)),
			list(3, list(/obj/item/weapon/material/sword/bolo)),
			list(2, list(/obj/item/weapon/material/sword/katana, /obj/item/clothing/accessory/storage/sheath/katana)),
			list(2, list(/obj/item/weapon/material/sword/zweihander)),
			list(3, list(/obj/item/weapon/material/hatchet/battleaxe)),
			list(3, list(/obj/item/weapon/melee/mace)),
			list(3, list(/obj/item/weapon/material/spear/halberd)),
			list(3, list(/obj/item/weapon/material/spear/sarissa/pike)),
			list(3, list(/obj/item/weapon/macuahuitl)),
			list(2, list(/obj/item/weapon/storage/belt/throwing/ninja)),
			list(4, list(/obj/item/weapon/gun/projectile/bow/shortbow, /obj/item/weapon/storage/backpack/quiver/medieval)),
			list(3, list(/obj/item/weapon/gun/projectile/bow/longbow, /obj/item/weapon/storage/backpack/quiver/medieval)),
			list(2, list(/obj/item/weapon/gun/projectile/bow/compoundbow, /obj/item/weapon/storage/backpack/quiver/medieval)),
			list(3, list(/obj/item/weapon/gun/projectile/bow/crossbow, /obj/item/weapon/storage/backpack/quiver/crossbow))),
		"gear" = list(
			list(4, list(/obj/item/weapon/material/kitchen/utensil/knife/survival)),
			list(3, list(/obj/item/weapon/material/kitchen/utensil/knife/bowie)),
			list(3, list(/obj/item/weapon/material/kitchen/utensil/knife/military)),
			list(3, list(/obj/item/weapon/material/kitchen/utensil/knife/trench)),
			list(3, list(/obj/item/weapon/material/kitchen/utensil/knife/tanto)),
			list(3, list(/obj/item/weapon/material/kitchen/utensil/knife/butcher)),
			list(3, list(/obj/item/weapon/material/hatchet)),
			list(3, list(/obj/item/weapon/melee/classic_baton/big_club)),
			list(4, list(/obj/item/weapon/storage/backpack/satchel)),
			list(4, list(/obj/item/stack/medical/bruise_pack/bint)),
			list(3, list(/obj/item/weapon/pill_pack/antitox, /obj/item/weapon/pill_pack/tramadol)),
			list(3, list(/obj/item/clothing/mask/gas/modern)),
			list(3, list(/obj/item/weapon/shield/roman)),
			list(3, list(/obj/item/clothing/head/helmet/medieval/coif)),
			list(2, list(/obj/item/clothing/suit/armor/medieval/chainmail)),
			list(2, list(/obj/item/weapon/reagent_containers/food/drinks/bottle/small/healing/vigorous)),
			list(2, list(/obj/item/weapon/reagent_containers/food/drinks/bottle/small/stamina/vigorous)),
			list(2, list(/obj/item/weapon/grenade/smokebomb)),
			list(2, list(/obj/item/weapon/grenade/flashbang)),
			list(1, list(/obj/item/weapon/grenade/dynamite/ready, /obj/item/weapon/flame/lighter)),
			list(2, list(/obj/item/weapon/horn)),
			list(3, list(/obj/item/weapon/storage/backpack/quiver/medieval)),
			list(3, list(/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin))),
		"food" = list(
			list(4, list(/obj/item/weapon/reagent_containers/food/snacks/bun)),
			list(4, list(/obj/item/weapon/reagent_containers/food/snacks/grown/apple)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/burger)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/beetsoup)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/noodles)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/ramen)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/driedmeat/minced_driedmeat)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/sausage/salted/salami)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/grown/grapes)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/grown/carrot)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/grown/tomato)),
			list(3, list(/obj/item/weapon/reagent_containers/food/snacks/grown/cabbage)),
			list(2, list(/obj/item/weapon/reagent_containers/food/snacks/grown/watermelon)),
			list(2, list(/obj/item/weapon/reagent_containers/food/snacks/grown/cinchona)),
			list(2, list(/obj/item/weapon/storage/box/canned)),
			list(3, list(/obj/item/weapon/reagent_containers/food/drinks/drinkingglass/waterskin))),
		"feast weapons" = list(
			list(3, list(/obj/item/weapon/material/sword/longsword)),
			list(3, list(/obj/item/weapon/material/sword/broadsword)),
			list(3, list(/obj/item/weapon/material/spear/halberd)),
			list(3, list(/obj/item/weapon/melee/mace)),
			list(2, list(/obj/item/weapon/material/sword/zweihander)),
			list(2, list(/obj/item/weapon/gun/projectile/bow/compoundbow, /obj/item/weapon/storage/backpack/quiver/medieval)),
			list(2, list(/obj/item/weapon/gun/projectile/bow/crossbow, /obj/item/weapon/storage/backpack/quiver/crossbow))),
		"feast armor" = list(
			list(3, list(/obj/item/clothing/suit/armor/medieval/chainmail, /obj/item/clothing/head/helmet/medieval/coif_helmet)),
			list(3, list(/obj/item/clothing/suit/armor/medieval/iron_chestplate, /obj/item/clothing/head/helmet/medieval/helmet2)),
			list(2, list(/obj/item/clothing/suit/armor/ancient/scale, /obj/item/weapon/shield/roman))),
		"feast medicine" = list(
			list(3, list(/obj/item/stack/medical/advanced/bruise_pack, /obj/item/weapon/pill_pack/tramadol)),
			list(3, list(/obj/item/stack/medical/advanced/bruise_pack, /obj/item/weapon/pill_pack/antitox)),
			list(2, list(/obj/item/weapon/pill_pack/pervitin, /obj/item/weapon/pill_pack/antitox, /obj/item/weapon/pill_pack/tramadol))))

/// Draws an entry from the loot table called name and returns its item paths.
/obj/map_metadata/battleroyale/hunger_games/proc/draw_loot(name)
	if (!length(loot_left[name]))
		loot_left[name] = arena_loot_tables()[name]
	var/list/table = loot_left[name]
	var/total = 0
	for (var/list/entry in table)
		total += entry[1]
	var/roll = rand(1, total)
	for (var/i in 1 to length(table))
		var/list/entry = table[i]
		roll -= entry[1]
		if (roll <= 0)
			table.Cut(i, i + 1)
			return entry[2]
	return list()

/// Fills the Cornucopia's crates. Each stands on a marker that names its table.
/obj/map_metadata/battleroyale/hunger_games/proc/fill_cornucopia()
	. = 0
	for (var/obj/effect/arena_spot/S in arena_spots)
		if (S.kind == "feast")
			continue
		var/obj/structure/closet/crate/C = locate() in get_turf(S) // any storey: the arena has none, and the marker lies under its crate
		if (!C)
			continue
		for (var/i in 1 to (S.kind == "food" ? ARENA_FOOD_PER_CRATE : 1))
			for (var/path in draw_loot(S.kind))
				new path(C)
		.++

#undef ARENA_FOOD_PER_CRATE
