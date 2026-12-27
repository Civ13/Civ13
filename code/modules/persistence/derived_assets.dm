// Fields that only hold art or sound handles rebuilt from type defaults.
// The savefile writer embeds a full copy of every .dmi/.ogg resource stored in
// a field, per entry. On the 2026-11-04 Gaia backup these copies were most of
// 2.sav: each animal's riding overlay held two copies of its icon file (about
// 330 KB), and every animal and item repeated its sound and in-hand icon lists.
// Exclude them on export and on legacy import; constructors already build the
// type defaults, and after_load refreshes the overlay from restored fields.

/mob/living/simple_animal/persistence_runtime_var(key)
	return key == "cover_overlay" || key == "wandersounds" || key == "hostilesounds" || ..()

/mob/living/simple_animal/after_load()
	. = ..()
	// New() built this from the type's icon; icon and icon_riding may be restored.
	cover_overlay = image("icon" = icon, "icon_state" = icon_riding, "layer" = RIDER_LAYER + 0.01)
	// Mounts used to stand just under MOB_LAYER, and saves kept that layer; they stand with the other creatures now.
	if (stat != DEAD && layer == MOB_LAYER - 0.01)
		layer = initial(layer)
	// Spawners do not save their head count; restored animals rebuild it.
	if (istype(origin, /obj/effect/spawner/mobspawner))
		var/obj/effect/spawner/mobspawner/O = origin
		O.register_spawned(src)
	if (isturf(loc))
		npc_spatial_index_mob(src)
	else
		npc_lod_track_live_id(src)

/mob/living/simple_animal/goat/after_load()
	. = ..()
	if (lamb)
		wandersounds = list('sound/animals/goat/baby_goat_1.ogg','sound/animals/goat/baby_goat_2.ogg')

/obj/item/persistence_runtime_var(key)
	return key == "item_icons" || ..()

/obj/structure/bed/bedroll/persistence_runtime_var(key)
	return key == "cover_overlay" || key == "use_cycle" || ..()

// A material stack's crafting recipes are rebuilt from its material in New() and
// again whenever someone opens the list. Saving them wrote thousands of recipe
// datums per level (about 2,200 on Gaia's level 1 and 5,200 on level 2, 2026-11-13).
/obj/item/stack/material/persistence_runtime_var(key)
	return key == "recipes" || ..()

// The same list on the material itself. A saved item's material (a stack's,
// a weapon's, a chair's padding) is written whole with its level, and its
// recipes came along: every recipe datum the material had built. Gaia's
// 2026-12-09 save held tens of thousands. get_recipes_civs() builds the list
// again on use.
/material/persistence_runtime_var(key)
	return key == "recipes" || ..()
