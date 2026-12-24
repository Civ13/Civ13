// Faction stockpiles, after Pocket Stronghold's (and Dwarf Fortress's). The
// leader, or an officer with the "stores" power (faction_offices.dm), marks out
// a stockpile: a named rectangle of floor, up to STOCKPILE_MAX_SIDE a side, for
// one kind of goods or for anything. Stockpiles move nothing by themselves and
// lock nothing: anyone can still walk in and take what lies there. They let a
// faction count what it has, and tell its away workers where goods belong
// (faction_away_work.dm).
//
// A field or a woodlot (faction_work_details.dm) is marked out the same way. It
// holds no goods: away workers farm the one and fell the trees in the other.
//
// Stockpiles (Faction tab) is a tally, not a remote view: a member counts the
// stockpile they stand in or beside, and the faction keeps that count with who
// made it and when. Stacks count by amount, and goods in unlocked bags, chests
// and crates count too. Goods in sight that a stockpile would take are listed
// as lying loose. Show the borders draws each stockpile's tint for the viewer
// alone, for a minute.
//
// State lives in map.faction_recruitment["stockpiles"] (durable, renamed with
// the faction in recruitment_rename_faction()):
//   faction -> list(list("name", "kind", "x1", "y1", "x2", "y2", "z", "storey",
//                "counts", "counted_by", "counted_at"), ...)

#define STOCKPILE_MAX_SIDE 10
#define STOCKPILE_MAX_COUNT 20
#define STOCKPILE_COUNT_REACH 1
#define STOCKPILE_LOOSE_VIEW 7
#define STOCKPILE_BORDER_TIME (60 SECONDS)
#define STOCKPILE_ANYTHING "anything"
#define STOCKPILE_LOFT_BORDER_LAYER 9.05 // over a loft's floor (9), under its walls and items (loft_storeys.dm)

/// The kinds of goods a stockpile can be for, besides anything.
/proc/faction_stockpile_kinds()
	return list("food", "drink", "seeds", "wood", "stone and clay", "ore", "metal", "cloth and hides", "tools", "weapons", "clothing", "medicine")

/// The kind of goods I is, or null for goods no stockpile kind names.
/proc/faction_stockpile_kind_of(obj/item/I)
	if (!istype(I))
		return null
	if (istype(I, /obj/item/stack/farming/seeds))
		return "seeds"
	if (istype(I, /obj/item/weapon/reagent_containers/food/snacks))
		return "food"
	if (istype(I, /obj/item/weapon/reagent_containers/food/drinks))
		return "drink"
	if (istype(I, /obj/item/stack/medical))
		return "medicine"
	if (istype(I, /obj/item/stack/ore))
		return "ore"
	if (istype(I, /obj/item/clothing))
		return "clothing"
	if (istype(I, /obj/item/weapon/gun) || istype(I, /obj/item/weapon/material/sword) || istype(I, /obj/item/weapon/material/spear) || istype(I, /obj/item/ammo_casing) || istype(I, /obj/item/ammo_magazine))
		return "weapons"
	if (I.tool_flags)
		return "tools"
	if (istype(I, /obj/item/weapon/clay/advclaybricks))
		return "stone and clay"
	if (istype(I, /obj/item/weapon/roofbuilder))
		return I.flammable ? "wood" : "stone and clay"
	if (!istype(I, /obj/item/stack/material))
		return null
	var/list/materials = faction_stockpile_material_kinds()
	for (var/kind in materials)
		for (var/path in materials[kind])
			if (istype(I, path))
				return kind
	return null

/// The kinds as picker rows, each with something of its kind as its picture.
/proc/faction_stockpile_kind_options()
	var/list/pictures = list(STOCKPILE_ANYTHING = /obj/structure/closet/crate, "food" = /obj/item/weapon/reagent_containers/food/snacks/grown/apple, "drink" = /obj/item/weapon/reagent_containers/food/drinks/bottle/small/beer,
		"seeds" = /obj/item/stack/farming/seeds/wheat, "wood" = /obj/item/stack/material/wood, "stone and clay" = /obj/item/stack/material/stone, "ore" = /obj/item/stack/ore/iron, "metal" = /obj/item/stack/material/iron,
		"cloth and hides" = /obj/item/stack/material/cloth, "tools" = /obj/item/weapon/hammer, "weapons" = /obj/item/weapon/material/spear, "clothing" = /obj/item/clothing/under/expensive, "medicine" = /obj/item/stack/medical/bruise_pack)
	var/list/holds = list(STOCKPILE_ANYTHING = "Every kind of goods in this list.", "food" = "Anything to eat, cooked or raw.", "drink" = "Drinks and the vessels they come in.",
		"seeds" = "Seeds for sowing.", "wood" = "Logs, planks, bamboo, and wood or thatch roofing.", "stone and clay" = "Stone, bricks, marble, clay, concrete and tile roofing.", "ore" = "Ore from the ground.", "metal" = "Smelted metal.",
		"cloth and hides" = "Cloth, rope, wool, fibres, leather and pelts.", "tools" = "Hammers, axes, picks, shovels, knives and other hand tools.", "weapons" = "Guns, bows, swords, spears and ammunition.",
		"clothing" = "Clothes, armour, hats and shoes.", "medicine" = "Bandages and other medical supplies.")
	. = list()
	for (var/kind in list(STOCKPILE_ANYTHING) + faction_stockpile_kinds())
		. += list(picker_option(kind, holds[kind], pictures[kind]))
	. += list(picker_option("field", "No goods: members working while away reap ripe crops here and sow the ploughed plots again.", /obj/item/weapon/plough),
		picker_option("woodlot", "No goods: members working while away fell the trees here.", /obj/item/weapon/material/hatchet))

// Material stacks by kind. A proc, so no global list grows (civ13-global-init-limit).
/proc/faction_stockpile_material_kinds()
	var/static/list/kinds
	if (!kinds)
		kinds = list(
			"wood" = list(/obj/item/stack/material/wood, /obj/item/stack/material/woodplank, /obj/item/stack/material/crude_plank, /obj/item/stack/material/wood_piece, /obj/item/stack/material/bamboo),
			"stone and clay" = list(/obj/item/stack/material/stone, /obj/item/stack/material/stonebrick, /obj/item/stack/material/sandstone, /obj/item/stack/material/marble, /obj/item/stack/material/marblebrick, /obj/item/stack/material/obsidian, /obj/item/stack/material/clay, /obj/item/stack/material/terracotta, /obj/item/stack/material/concrete),
			"metal" = list(/obj/item/stack/material/iron, /obj/item/stack/material/steel, /obj/item/stack/material/copper, /obj/item/stack/material/bronze, /obj/item/stack/material/brass, /obj/item/stack/material/tin, /obj/item/stack/material/lead, /obj/item/stack/material/zinc, /obj/item/stack/material/silver, /obj/item/stack/material/gold, /obj/item/stack/material/aluminium),
			"cloth and hides" = list(/obj/item/stack/material/cloth, /obj/item/stack/material/woolcloth, /obj/item/stack/material/wool, /obj/item/stack/material/cotton, /obj/item/stack/material/flax, /obj/item/stack/material/hemp, /obj/item/stack/material/silk, /obj/item/stack/material/rope, /obj/item/stack/material/leather, /obj/item/stack/material/pelt, /obj/item/stack/material/rawhide, /obj/item/stack/material/wethide, /obj/item/stack/material/dryhide, /obj/item/stack/material/hairlesshide, /obj/item/stack/material/straw))
	return kinds

/// kind when a stockpile, field or woodlot may be of it, else STOCKPILE_ANYTHING.
/proc/faction_stockpile_kind(kind)
	return (kind in faction_stockpile_kinds() + faction_work_area_kinds()) ? kind : STOCKPILE_ANYTHING

/// TRUE when a stockpile of kind takes I.
/proc/faction_stockpile_takes(kind, obj/item/I)
	var/of = faction_stockpile_kind_of(I)
	return of && (kind == STOCKPILE_ANYTHING || kind == of)

/// Adds I to a kind-to-count list, stacks by amount.
/proc/faction_stockpile_count_item(obj/item/I, list/counts)
	var/kind = faction_stockpile_kind_of(I)
	if (!kind)
		return
	var/amount = 1
	if (istype(I, /obj/item/stack))
		var/obj/item/stack/S = I
		amount = max(1, S.amount)
	counts[kind] = (counts[kind] || 0) + amount

/proc/faction_stockpile_tint(kind)
	var/static/list/colors = list("food" = "#60c040", "drink" = "#4080c0", "seeds" = "#a0d060", "wood" = "#a07850", "stone and clay" = "#909090", "ore" = "#806040",
		"metal" = "#c0c0c0", "cloth and hides" = "#c08060", "tools" = "#e0c040", "weapons" = "#c04040", "clothing" = "#a060c0", "medicine" = "#e06080", "field" = "#d0b040", "woodlot" = "#306030")
	return colors[kind] || "#ffffff"

/// A short words-for-where, as players see it.
/proc/faction_stockpile_where(list/row)
	var/storey = row["storey"]
	return "[row["x2"] - row["x1"] + 1]x[row["y2"] - row["y1"] + 1] at [row["x1"]], [row["y1"]][storey ? ", [chute_storey_name(storey)]" : ""]"

// --- State --------------------------------------------------------------------

/// faction -> its stockpile rows, creating the store when missing.
/obj/map_metadata/proc/stockpile_state()
	var/list/S = recruitment_state()
	if (!islist(S["stockpiles"]))
		S["stockpiles"] = list()
	return S["stockpiles"]

/// The faction's stockpile rows, dropping malformed ones.
/obj/map_metadata/proc/faction_stockpiles(faction)
	if (!istext(faction) || !length(faction) || faction == "none")
		return list()
	var/list/S = stockpile_state()
	var/list/rows = S[faction]
	if (!islist(rows))
		return list()
	for (var/list/row in rows.Copy())
		if (!faction_stockpile_row_valid(row))
			rows -= list(row)
	return rows

/proc/faction_stockpile_row_valid(list/row)
	if (!islist(row) || !istext(row["name"]) || !istext(row["kind"]))
		return FALSE
	for (var/key in list("x1", "y1", "x2", "y2", "z", "storey"))
		if (!isnum(row[key]))
			return FALSE
	return row["x2"] >= row["x1"] && row["y2"] >= row["y1"] && row["x2"] - row["x1"] < STOCKPILE_MAX_SIDE && row["y2"] - row["y1"] < STOCKPILE_MAX_SIDE && row["z"] >= 1 && row["z"] <= world.maxz

/proc/faction_stockpile_contains(list/row, turf/T, storey = 0)
	return T && T.z == row["z"] && storey == row["storey"] && T.x >= row["x1"] && T.x <= row["x2"] && T.y >= row["y1"] && T.y <= row["y2"]

/proc/faction_stockpile_turfs(list/row)
	return block(locate(row["x1"], row["y1"], row["z"]), locate(row["x2"], row["y2"], row["z"]))

/// The faction's stockpile on T (on storey), or null.
/obj/map_metadata/proc/faction_stockpile_at(faction, turf/T, storey = 0)
	for (var/list/row in faction_stockpiles(faction))
		if (faction_stockpile_contains(row, T, storey))
			return row
	return null

/// The faction's stockpile on T for goods, not a field or woodlot, or null.
/obj/map_metadata/proc/faction_stockpile_stored_at(faction, turf/T, storey = 0)
	var/list/row = faction_stockpile_at(faction, T, storey)
	return row && !(row["kind"] in faction_work_area_kinds()) ? row : null

/// "stockpile", "field" or "woodlot".
/proc/faction_stockpile_noun(list/row)
	return (row["kind"] in faction_work_area_kinds()) ? row["kind"] : "stockpile"

/// The faction's stockpile called name, or null.
/obj/map_metadata/proc/faction_stockpile_named(faction, name)
	for (var/list/row in faction_stockpiles(faction))
		if (row["name"] == name)
			return row
	return null

/// Who may mark out and remove the faction's stockpiles.
/obj/map_metadata/proc/can_manage_stockpiles(mob/living/human/H, faction)
	return faction_power(H, faction, "stores")

/// Marks out a stockpile from corner (x, y, z), width by height. Returns its row, or why not.
/obj/map_metadata/proc/add_faction_stockpile(faction, name, kind, x, y, z, width, height, storey = 0)
	if (!istext(faction) || !length(faction) || faction == "none")
		return "You belong to no faction."
	var/list/rows = faction_stockpiles(faction)
	if (rows.len >= STOCKPILE_MAX_COUNT)
		return "[faction] has as many stockpiles as it can keep track of."
	width = clamp(round(width), 1, STOCKPILE_MAX_SIDE)
	height = clamp(round(height), 1, STOCKPILE_MAX_SIDE)
	name = sanitize(name, 32, FALSE)
	if (!length(name))
		name = "Stockpile [rows.len + 1]"
	if (faction_stockpile_named(faction, name))
		return "[faction] already has a stockpile called [name]."
	var/list/row = list("name" = name, "kind" = faction_stockpile_kind(kind), "x1" = x, "y1" = y,
		"x2" = min(x + width - 1, world.maxx), "y2" = min(y + height - 1, world.maxy), "z" = z, "storey" = isnum(storey) ? storey : 0)
	for (var/list/other in rows)
		if (other["z"] == z && other["storey"] == row["storey"] && other["x1"] <= row["x2"] && row["x1"] <= other["x2"] && other["y1"] <= row["y2"] && row["y1"] <= other["y2"])
			return "That overlaps [other["name"]], a [faction_stockpile_noun(other)]."
	var/list/S = stockpile_state()
	if (!islist(S[faction]))
		S[faction] = list()
	var/list/kept = S[faction]
	kept[++kept.len] = row
	return row

/obj/map_metadata/proc/remove_faction_stockpile(faction, list/row)
	var/list/S = stockpile_state()
	var/list/rows = S[faction]
	if (islist(rows))
		rows -= list(row)
	faction_work_board(faction)?.work_orders_drop_hauls(row["name"])

// --- Counting -----------------------------------------------------------------

/// TRUE when H stands in the stockpile or beside it, on its storey.
/proc/faction_stockpile_beside(list/row, mob/living/human/H)
	var/turf/T = get_turf(H)
	return T && T.z == row["z"] && storey_of(H) == row["storey"] && T.x >= row["x1"] - STOCKPILE_COUNT_REACH && T.x <= row["x2"] + STOCKPILE_COUNT_REACH && T.y >= row["y1"] - STOCKPILE_COUNT_REACH && T.y <= row["y2"] + STOCKPILE_COUNT_REACH

/// TRUE when nothing opaque stands between from and T. Light does not matter.
/proc/faction_stockpile_in_sight(turf/from, turf/T)
	for (var/turf/between in getline(from, T))
		if (between == from || between == T)
			continue
		if (between.opacity)
			return FALSE
		for (var/atom/movable/AM in between) // any storey: nothing up on a storey is opaque
			if (AM.opacity)
				return FALSE
	return !T.opacity

/// What can be seen in O by opening it, or null when it is locked or sealed.
/proc/faction_stockpile_inside(obj/O)
	var/datum/lock/L = host_lock(O)
	if (L?.locked)
		return null
	if (istype(O, /obj/structure/closet))
		var/obj/structure/closet/box = O
		return box.locked ? null : box.contents
	if (istype(O, /obj/structure/storage_container))
		var/obj/structure/storage_container/chest = O
		return chest.stored_items()
	if (istype(O, /obj/item/weapon/storage/lockbox))
		var/obj/item/weapon/storage/lockbox/strongbox = O
		if (strongbox.is_shut())
			return null
	if (istype(O, /obj/item/weapon/storage))
		var/obj/item/weapon/storage/bag = O
		if (!bag.storage_contents_accessible())
			return null
	return O.contents

/// Kind of goods to how many H finds in the stockpile, in unlocked bags, chests and crates included. What stands behind a wall or shut door is left out.
/proc/faction_stockpile_count(list/row, mob/living/human/H)
	. = list()
	for (var/turf/T as anything in faction_stockpile_turfs(row))
		if (!faction_stockpile_in_sight(get_turf(H), T))
			continue
		for (var/obj/O in T) // any storey: the storey is checked below
			if (O.invisibility > H.see_invisible || storey_of(O) != row["storey"])
				continue
			if (istype(O, /obj/item))
				faction_stockpile_count_item(O, .)
			else if (!istype(O, /obj/structure/closet) && !istype(O, /obj/structure/storage_container))
				continue
			for (var/obj/item/inner in faction_stockpile_inside(O))
				faction_stockpile_count_item(inner, .)

/// H counts the stockpile, and the faction keeps the tally. Returns FALSE when H is not beside it.
/proc/faction_stockpile_tally(list/row, mob/living/human/H)
	if (!faction_stockpile_beside(row, H))
		return FALSE
	row["counts"] = faction_stockpile_count(row, H)
	row["counted_by"] = H.real_name
	row["counted_at"] = recruitment_now()
	return TRUE

/// Goods lying loose in H's sight, outside the faction's stockpiles, that one of them takes: kind -> count.
/obj/map_metadata/proc/faction_loose_goods(faction, mob/living/human/H)
	. = list()
	var/list/rows = faction_stockpiles(faction)
	if (!rows.len)
		return
	var/storey = storey_of(H)
	for (var/obj/item/I in view(STOCKPILE_LOOSE_VIEW, H))
		if (!isturf(I.loc) || I.anchored || I.invisibility > H.see_invisible || storey_of(I) != storey)
			continue
		if (!faction_stockpile_stored_at(faction, I.loc, storey) && faction_stockpile_wanted(rows, I, storey, I.z))
			faction_stockpile_count_item(I, .)

/// TRUE when a stockpile among rows, on z and storey (null: any storey), takes I.
/proc/faction_stockpile_wanted(list/rows, obj/item/I, storey, z)
	for (var/list/row in rows)
		if (row["z"] == z && (isnull(storey) || row["storey"] == storey) && faction_stockpile_takes(row["kind"], I))
			return TRUE
	return FALSE

/proc/faction_stockpile_counts_text(list/counts)
	var/list/parts = list()
	for (var/kind in counts)
		parts += "[counts[kind]] [kind]"
	return parts.len ? english_list(parts) : "nothing"

/// The stocks panel's sections, after H counts the stockpiles they stand beside.
/obj/map_metadata/proc/faction_stocks_sections(faction, mob/living/human/H)
	var/list/rows = faction_stockpiles(faction)
	var/list/items = list()
	var/list/totals = list()
	for (var/list/row in rows)
		if (row["kind"] in faction_work_area_kinds())
			items += list(panel_item("[row["name"]] ([row["kind"]])", faction_stockpile_where(row)))
			continue
		faction_stockpile_tally(row, H)
		var/list/counts = row["counts"]
		var/tally = "not counted yet"
		if (islist(counts))
			tally = "[faction_stockpile_counts_text(counts)], counted by [row["counted_by"]] on [faction_seal_date(row["counted_at"])]"
			for (var/kind in counts)
				totals[kind] = (totals[kind] || 0) + counts[kind]
		items += list(panel_item("[row["name"]] ([row["kind"]])", "[faction_stockpile_where(row)]: [tally]"))
	var/list/sections = list(panel_section("Stockpiles of [faction]", notes = list("Stand in or beside a stockpile to count it again. Locked containers and goods behind a wall or shut door are left out."), items = items, empty = "[faction] has no stockpiles yet."))
	if (rows.len)
		sections += list(panel_section("All stockpiles, by the last counts", notes = list(faction_stockpile_counts_text(totals))))
		sections += list(panel_section("Lying loose in sight", notes = list(faction_stockpile_counts_text(faction_loose_goods(faction, H)))))
	return sections

/// Draws the faction's stockpiles for C alone, for STOCKPILE_BORDER_TIME.
/proc/faction_stockpile_show_borders(client/C, faction, z)
	if (!C || !map)
		return 0
	var/list/shown = list()
	for (var/list/row in map.faction_stockpiles(faction))
		if (row["z"] != z)
			continue
		for (var/turf/T as anything in faction_stockpile_turfs(row))
			var/image/I = image('icons/effects/effects.dmi', T, "white", row["storey"] > 0 ? STOCKPILE_LOFT_BORDER_LAYER : TURF_LAYER + 0.05)
			I.color = faction_stockpile_tint(row["kind"])
			I.alpha = 60
			I.mouse_opacity = 0
			shown += I
	if (!shown.len)
		return 0
	C.images += shown
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(faction_stockpile_hide_borders), C, shown), STOCKPILE_BORDER_TIME)
	return shown.len

/proc/faction_stockpile_hide_borders(client/C, list/shown)
	if (C)
		C.images -= shown

// --- Verb ---------------------------------------------------------------------

/// Verb: see the faction's stocks, and mark out or remove stockpiles.
/mob/living/human/proc/faction_stockpiles_menu()
	set name = "Stockpiles"
	set category = "Faction"
	set desc = "See what your faction has in its stockpiles, and mark out new ones."
	var/faction = civilization
	if (!map || !faction || faction == "none")
		to_chat(src, SPAN_NOTICE("You belong to no faction."))
		return
	var/list/choices = list(
		picker_option("See the stocks", "Count the stockpiles you stand in or beside, and read the last counts of the others.", /obj/item/weapon/paper),
		picker_option("Show the borders", "Tint the stockpiles on your screen for a minute.", /obj/structure/closet/crate))
	if (map.can_manage_stockpiles(src, faction))
		choices += list(
			picker_option("Mark out a stockpile here", "Or a field or woodlot for members working while away. You stand at its south-west corner.", /obj/item/stack/material/wood),
			picker_option("Remove the stockpile here", "The goods stay where they are.", /obj/item/weapon/material/hatchet))
	var/choice = pick_option(src, "Stockpiles of [faction]", "Stockpiles", choices, "See the stocks")
	if (!choice || civilization != faction || stat != CONSCIOUS)
		return
	switch (choice)
		if ("See the stocks")
			open_panel(src, "Stockpiles", 480, 520, map.faction_stocks_sections(faction, src), ui_key = "faction_stockpiles")
		if ("Show the borders")
			var/turf/T = get_turf(src)
			if (!faction_stockpile_show_borders(client, faction, T?.z))
				to_chat(src, SPAN_NOTICE("[faction] has no stockpiles on this level."))
		if ("Mark out a stockpile here")
			var/turf/T = get_turf(src)
			var/storey = storey_of(src)
			if (!T || map.faction_stockpile_at(faction, T, storey))
				to_chat(src, SPAN_WARNING("Stand where the stockpile's south-west corner should be, outside any other stockpile."))
				return
			var/kind = pick_option(src, "What is it for?", "New stockpile", faction_stockpile_kind_options(), STOCKPILE_ANYTHING)
			if (!kind)
				return
			var/width = player_input(src, "How wide, east from here? (1 to [STOCKPILE_MAX_SIDE])", "New stockpile", 3, "num", null, TRUE)
			var/height = player_input(src, "How deep, north from here? (1 to [STOCKPILE_MAX_SIDE])", "New stockpile", 3, "num", null, TRUE)
			if (!isnum(width) || !isnum(height))
				return
			var/name = player_input(src, "Name it.", "New stockpile", capitalize(kind), "text", null, TRUE)
			if (isnull(name))
				return
			// The prompts above block; check again.
			if (civilization != faction || stat != CONSCIOUS || get_turf(src) != T || storey_of(src) != storey || !map.can_manage_stockpiles(src, faction))
				return
			var/result = map.add_faction_stockpile(faction, name, kind, T.x, T.y, T.z, width, height, storey)
			if (istext(result))
				to_chat(src, SPAN_WARNING(result))
				return
			var/list/row = result
			to_chat(src, SPAN_NOTICE("You mark out a [faction_stockpile_noun(row)], [row["name"]], [faction_stockpile_where(row)]."))
			faction_stockpile_show_borders(client, faction, T.z)
		if ("Remove the stockpile here")
			if (!map.can_manage_stockpiles(src, faction))
				return
			var/list/row = map.faction_stockpile_at(faction, get_turf(src), storey_of(src))
			if (!row)
				to_chat(src, SPAN_WARNING("You are not standing in one of [faction]'s stockpiles."))
				return
			map.remove_faction_stockpile(faction, row)
			to_chat(src, SPAN_NOTICE("[row["name"]] is no longer a [faction_stockpile_noun(row)]."))

#undef STOCKPILE_MAX_SIDE
#undef STOCKPILE_MAX_COUNT
#undef STOCKPILE_COUNT_REACH
#undef STOCKPILE_LOOSE_VIEW
#undef STOCKPILE_BORDER_TIME
#undef STOCKPILE_ANYTHING
#undef STOCKPILE_LOFT_BORDER_LAYER
