// A Buried Ruin (docs/treasure-maps/README.md): the small world under a stair
// dug at a treasure map's X (ruin_maps.dm). It rides the mine slots: the host
// holds it in an expedition slot as a mine of flavor ruin_survey,
// ruin_expedition or ruin_deep (scripts/shard-group/mine_records.py), so
// everything a mine world does applies (mine_world.dm): the way up, sleepers
// carried up, the spill into the entrance store at the stair once nobody is
// inside. What differs:
//
// - The map is a ring of old rooms (tools/procedural_maps/ruin.py), built
//   from the seed the ruin was issued with, never rock to dig.
// - Its caches are sealed until opened. A cache is filled the first time it
//   opens, from the ruin's epoch and tier (docs/treasure-maps/LOOT_BY_EPOCH.md,
//   EXPEDITION_TIERS.md), the draw fixed by the seed and the cache's slot, so
//   reloading or reopening never rolls again. A cache never opened gives
//   nothing.
// - The run has a deadline by tier (12, 20 or 30 minutes), from the first
//   character arriving, not from the world starting. When it runs out the
//   ruin falls in like a mine's timed collapse: everyone still inside is
//   hurried up the stair with what they carry.
// - Once explored, a ruin never forms again: the host marks it spent when its
//   world gathered its spill (expedition_slots.py release_mine).

#define RUIN_EPOCH_MAX 9

/area/caribbean/void/caves/ruins
	name = "the buried ruins"
	icon_state = "blue2"

/obj/map_metadata/nomads/mine/ruin
	title = "A Buried Ruin"
	description = "Old rooms under the ground, under a stair dug where a treasure map's X was."
	battle_name = "buried ruin"
	mission_start_message = "<big>Old stone on every side. The way up is in the arrival room.</big>"
	dig_down_underground = FALSE

/obj/map_metadata/nomads/mine/ruin/New()
	..()
	var/list/info = mine_world()
	if(info)
		title = "A Buried Ruin ([mine_world_text(info)])"

// The world's description when it is a buried ruin, or null.
/proc/ruin_world()
	if(!istype(map, /obj/map_metadata/nomads/mine/ruin))
		return null
	var/list/info = mine_world()
	return info && ruin_flavor_tier(info["flavor"]) && isnum(info["epoch"]) ? info : null

// 1, 2 or 3 for the three ruin flavors (Survey, Expedition, Deep Reliquary); 0 for any other.
/proc/ruin_flavor_tier(flavor)
	switch(flavor)
		if("ruin_survey") return 1
		if("ruin_expedition") return 2
		if("ruin_deep") return 3
	return 0

/proc/ruin_tier_name(flavor)
	switch(ruin_flavor_tier(flavor))
		if(1) return "Survey"
		if(2) return "Expedition"
		if(3) return "Deep Reliquary"
	return "ruin"

// docs/treasure-maps/EXPEDITION_TIERS.md: the time a party has, from the first arrival.
/proc/ruin_tier_minutes(flavor)
	switch(ruin_flavor_tier(flavor))
		if(1) return 12
		if(2) return 20
		if(3) return 30
	return 0

// The deadline of this ruin (deciseconds), or 0 in any other world.
/proc/ruin_world_deadline()
	var/list/info = ruin_world()
	return info ? (ruin_tier_minutes(info["flavor"]) MINUTES) : 0

// The arrival room's light: a torch mount whose torch never burns down.
/obj/structure/torch_stand/ruin_sconce
	name = "old sconce"
	desc = "A torch in an old iron sconce, still burning."
	not_movable = TRUE
	not_disassemblable = TRUE

/obj/structure/torch_stand/ruin_sconce/update_icon()
	icon_state = "torch_stand1_on"
	light_color = "#FCDA7C"
	light_range = 4
	set_light(1)

/obj/structure/torch_stand/ruin_sconce/attack_hand(mob/user)
	to_chat(user, SPAN_NOTICE("The sconce is rusted fast to the wall."))

// -- the caches ---------------------------------------------------------------

/obj/structure/closet/crate/ruin_cache
	name = "sealed cache"
	desc = "An old chest, its lid sealed with wax and grime. Whatever is inside has waited a long time."
	icon_state = "wood_chest"
	icon_opened = "wood_chest_opened"
	icon_closed = "wood_chest"
	anchored = TRUE
	health = 2000
	storage_capacity = 5 * MOB_MEDIUM
	map_storage_saved_vars = "density;icon_state;dir;name;pixel_x;pixel_y;sealed;opened"
	// What the cache is (docs/treasure-maps/LOOT_BY_EPOCH.md): supply, cache, premium or vault.
	var/slot = "supply"
	// TRUE until it is first opened and filled.
	var/sealed = TRUE

/obj/structure/closet/crate/ruin_cache/supply
	name = "storeroom chest"

/obj/structure/closet/crate/ruin_cache/cache
	name = "hidden cache"
	slot = "cache"

/obj/structure/closet/crate/ruin_cache/premium
	name = "guarded cache"
	slot = "premium"

/obj/structure/closet/crate/ruin_cache/vault
	name = "reliquary chest"
	desc = "A heavy chest bound in old metal, sealed since the ruin was buried."
	icon_state = "treasure_chest"
	icon_opened = "treasure_chest_opened"
	icon_closed = "treasure_chest"
	slot = "vault"

/obj/structure/closet/crate/ruin_cache/open()
	if(sealed && !opened)
		sealed = FALSE
		var/list/info = ruin_world()
		var/made = info ? ruin_cache_fill(src, info) : 0
		log_game("Ruin [info ? info["mine"] : "?"]: the [slot] cache at [x],[y],[z] was opened ([made] thing\s).")
		if(!made)
			visible_message(SPAN_NOTICE("The seal on [src] cracks. Nothing inside but dust."))
		else
			visible_message(SPAN_NOTICE("The seal on [src] cracks open."))
	return ..()

/obj/structure/closet/crate/ruin_cache/examine(mob/user)
	. = ..()
	if(sealed)
		to_chat(user, SPAN_NOTICE("Its seal is unbroken."))

// A fixed number from 0 to 99 for one draw of this ruin: the same every time.
/proc/ruin_draw(list/info, slot)
	var/hash = md5("[info["mine"]]:[info["seed"]]:[slot]")
	return hex2num(copytext(hash, 1, 5)) % 100

// docs/treasure-maps/LOOT_BY_EPOCH.md, one table per origin epoch: each slot two
// alternatives, list(path, quantity, weight), the first being the featured one.
/proc/ruin_loot_table(epoch)
	switch(clamp(round(epoch), 0, RUIN_EPOCH_MAX))
		if(0) return list(
			"supply" = list(list(/obj/item/stack/material/stone, 3, 70), list(/obj/item/stack/material/wood, 2, 30)),
			"cache" = list(list(/obj/item/stack/material/rope, 2, 65), list(/obj/item/stack/material/wood, 2, 35)),
			"vault" = list(list(/obj/item/flashlight/lantern/fat_lamp, 1, 60), list(/obj/item/clothing/accessory/storage/belt_pouch/cloth, 1, 40)))
		if(1) return list(
			"supply" = list(list(/obj/item/stack/material/sandstone, 3, 70), list(/obj/item/stack/material/stone, 3, 30)),
			"cache" = list(list(/obj/item/stack/material/rope, 2, 65), list(/obj/item/stack/material/wood, 2, 35)),
			"vault" = list(list(/obj/item/weapon/reagent_containers/glass/small_pot/copper_small, 1, 60), list(/obj/item/clothing/accessory/storage/belt_pouch/cloth, 1, 40)))
		if(2) return list(
			"supply" = list(list(/obj/item/stack/material/woodplank, 3, 70), list(/obj/item/stack/material/stonebrick, 3, 30)),
			"cache" = list(list(/obj/item/weapon/paper, 2, 65), list(/obj/item/stack/material/rope, 2, 35)),
			"vault" = list(list(/obj/item/flashlight/lantern, 1, 60), list(/obj/item/weapon/folder/red, 1, 40)))
		if(3) return list(
			"supply" = list(list(/obj/item/stack/material/glass, 3, 70), list(/obj/item/stack/material/woodplank, 3, 30)),
			"cache" = list(list(/obj/item/weapon/paper, 2, 65), list(/obj/item/stack/material/rope, 2, 35)),
			"vault" = list(list(/obj/item/weapon/compass, 1, 60), list(/obj/item/weapon/thermometer/empty, 1, 40)))
		if(4) return list(
			"supply" = list(list(/obj/item/stack/material/woodplank, 3, 70), list(/obj/item/stack/material/stonebrick, 3, 30)),
			"cache" = list(list(/obj/item/stack/material/cloth, 2, 65), list(/obj/item/stack/material/rope, 2, 35)),
			"vault" = list(list(/obj/item/train_lamp, 1, 60), list(/obj/item/clothing/shoes/workboots, 1, 40)))
		if(5) return list(
			"supply" = list(list(/obj/item/stack/material/glass, 3, 70), list(/obj/item/stack/material/woodplank, 3, 30)),
			"cache" = list(list(/obj/item/stack/cable_coil/blue, 2, 65), list(/obj/item/weapon/paper, 2, 35)),
			"vault" = list(list(/obj/item/connector, 1, 60), list(/obj/item/weapon/storage/backpack/duffel, 1, 40)))
		if(6) return list(
			"supply" = list(list(/obj/item/stack/material/stonebrick, 3, 70), list(/obj/item/stack/material/woodplank, 3, 30)),
			"cache" = list(list(/obj/item/stack/material/cloth, 2, 65), list(/obj/item/stack/material/rope, 2, 35)),
			"vault" = list(list(/obj/item/clothing/shoes/weather/climbing_boots, 1, 60), list(/obj/item/train_lamp, 1, 40)))
		if(7) return list(
			"supply" = list(list(/obj/item/stack/material/cloth, 3, 70), list(/obj/item/stack/material/woodplank, 3, 30)),
			"cache" = list(list(/obj/item/flashlight/flare/glowstick/blue, 2, 65), list(/obj/item/stack/material/rope, 2, 35)),
			"vault" = list(list(/obj/item/weapon/umbrella/nylon, 1, 60), list(/obj/item/clothing/accessory/storage/lanyard/retention, 1, 40)))
		if(8) return list(
			"supply" = list(list(/obj/item/stack/material/glass, 3, 70), list(/obj/item/stack/material/cloth, 3, 30)),
			"cache" = list(list(/obj/item/stack/cable_coil/blue, 2, 65), list(/obj/item/weapon/paper, 2, 35)),
			"vault" = list(list(/obj/item/weapon/analyser, 1, 60), list(/obj/item/weapon/cell/standard, 1, 40)))
	return list(
		"supply" = list(list(/obj/item/stack/material/woodplank, 3, 70), list(/obj/item/stack/material/glass, 3, 30)),
		"cache" = list(list(/obj/item/weapon/paper, 2, 65), list(/obj/item/flashlight/flare/glowstick/blue, 2, 35)),
		"vault" = list(list(/obj/item/weapon/telephone/mobile/smartphone, 1, 60), list(/obj/item/gps_receiver, 1, 40)))

// docs/treasure-maps/tier-profiles.json: units a slot gives at most, by tier.
/proc/ruin_slot_cap(slot, tier)
	switch(slot)
		if("supply") return tier >= 3 ? 4 : (tier == 2 ? 3 : 2)
		if("cache") return tier >= 2 ? 2 : 1
		if("premium") return tier >= 3 ? 2 : 0
		if("vault") return 1
	return 0

// The lot a slot gives: list(path, quantity), or null for none.
/proc/ruin_cache_lot(list/info, slot)
	var/tier = ruin_flavor_tier(info["flavor"])
	var/list/table = ruin_loot_table(info["epoch"])
	var/list/lots = table[slot == "premium" ? "cache" : slot]
	var/cap = ruin_slot_cap(slot, tier)
	if(!islist(lots) || lots.len != 2 || cap <= 0)
		return null
	var/list/lot
	if(slot == "vault")
		// Survey always draws the ordinary prize, Deep the featured one, Expedition 60/40.
		var/featured = tier >= 3 || (tier == 2 && ruin_draw(info, "vault") < lots[1][3])
		lot = featured ? lots[1] : lots[2]
	else
		lot = ruin_draw(info, slot) < lots[1][3] ? lots[1] : lots[2]
	var/amount = lot[2] + (slot == "supply" && tier >= 3 ? 1 : 0)
	return list(lot[1], min(amount, cap))

// Fills a cache the first time it is opened. Returns how many things it made.
/proc/ruin_cache_fill(obj/structure/closet/crate/ruin_cache/C, list/info)
	. = 0
	var/list/lots = list()
	var/list/lot = ruin_cache_lot(info, C.slot)
	if(lot)
		lots += list(lot)
	// A Deep Reliquary's vault adds one unit of the epoch's first supply.
	if(C.slot == "vault" && ruin_flavor_tier(info["flavor"]) >= 3)
		var/list/supply = ruin_loot_table(info["epoch"])["supply"]
		lots += list(list(supply[1][1], 1))
	for(var/list/L in lots)
		var/path = L[1]
		if(ispath(path, /obj/item/stack))
			new path(C, L[2])
			.++
		else
			for(var/i = 1 to L[2])
				new path(C)
				.++

#undef RUIN_EPOCH_MAX
