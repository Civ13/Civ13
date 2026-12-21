// Faction stockpiles and offline work controls, after Pocket Stronghold 13.
//
// A faction leader or officer marks out a named rectangle of floor, up to
// FACTION_STOCKPILE_MAX_SIDE a side, for one kind of goods or anything. The
// floor shows a tint of the stockpile's colour. Stockpiles only count goods,
// show what lies loose and let the work board ask for hauling:
//
// - Stockpiles (IC verb) shows what lies in each stockpile and on the ground,
//   lets managers mark out or remove a stockpile, and lets them post hauling
//   orders on the faction work board.
// - Hauling orders are unpaid work orders on the same board and count against
//   its order limit. They never hold or pay coins.
// - Offline work controls live on the work board: the faction can pause
//   offline work orders, and each member house can choose to rest while its
//   player is away. Personal study and workshop jobs are not affected.
//
// Records live under map.recruitment_state() with only text and numbers. The
// floor markings are transient effect objects and are drawn again when needed.

#define FACTION_STOCKPILE_MAX_SIDE 10
#define FACTION_STOCKPILE_MAX_COUNT 20
#define FACTION_STOCKPILE_HAUL_MIN 5
#define FACTION_STOCKPILE_NAME_MAX 32
#define FACTION_STOCKPILE_ANYTHING "anything"

/obj/map_metadata/var/tmp/list/faction_stockpiles_drawn

/datum/faction_stockpile
	var/faction
	var/name
	var/kind = FACTION_STOCKPILE_ANYTHING
	var/x1
	var/y1
	var/x2
	var/y2
	var/z

/datum/faction_stockpile/proc/turfs()
	return block(locate(x1, y1, z), locate(x2, y2, z))

/datum/faction_stockpile/proc/contains(turf/T)
	return istype(T) && T.z == z && T.x >= x1 && T.x <= x2 && T.y >= y1 && T.y <= y2

/datum/faction_stockpile/proc/takes(obj/item/I)
	return kind == FACTION_STOCKPILE_ANYTHING || faction_stockpile_trade_category(I) == kind

/datum/faction_stockpile/proc/tint()
	switch (kind)
		if ("metal bars")
			return "#c0c0c0"
		if ("weapons")
			return "#c04040"
		if ("shields")
			return "#c08040"
		if ("clothing and armour")
			return "#a060c0"
		if ("food")
			return "#60c040"
		if ("drink")
			return "#4080c0"
		if ("tools")
			return "#e0c040"
		if ("stone and wood")
			return "#a07850"
	return "#ffffff"

/datum/faction_stockpile/proc/draw()
	var/color = tint()
	for (var/turf/T in turfs())
		var/obj/effect/faction_stockpile_tile/tile
		for (var/obj/effect/faction_stockpile_tile/E in T)
			if (E.faction == faction && E.stockpile_name == name)
				tile = E
				break
		if (!tile)
			tile = new(T)
			tile.faction = faction
			tile.stockpile_name = name
		tile.name = "[name] stockpile"
		tile.color = color

/datum/faction_stockpile/proc/erase()
	for (var/turf/T in turfs())
		for (var/obj/effect/faction_stockpile_tile/E in T)
			if (E.faction == faction && E.stockpile_name == name)
				qdel(E)

// A stack counts its amount; everything else counts as one. Contents of items
// and structures on the stockpile tiles are counted one level down.
/datum/faction_stockpile/proc/count()
	. = list()
	for (var/turf/T in turfs())
		for (var/obj/item/I in T)
			if (QDELETED(I))
				continue
			faction_stockpile_count_item(I, .)
			for (var/obj/item/inner in I.contents)
				if (!QDELETED(inner))
					faction_stockpile_count_item(inner, .)
		for (var/obj/structure/S in T)
			for (var/obj/item/inner in S.contents)
				if (!QDELETED(inner))
					faction_stockpile_count_item(inner, .)

/datum/faction_stockpile/proc/to_list()
	return list("name" = name, "kind" = kind, "x1" = x1, "y1" = y1, "x2" = x2, "y2" = y2, "z" = z)

/obj/effect/faction_stockpile_tile
	name = "stockpile"
	icon = 'icons/effects/effects.dmi'
	icon_state = "white"
	alpha = 40
	layer = TURF_LAYER + 0.01
	mouse_opacity = FALSE
	anchored = TRUE
	density = FALSE
	should_save = FALSE
	var/faction
	var/stockpile_name

/// Returns the goods categories a stockpile may take.
/proc/faction_stockpile_categories()
	return list("metal bars", "weapons", "shields", "clothing and armour", "food", "drink", "tools", "stone and wood")

/// Returns the shown label of a stockpile kind.
/proc/faction_stockpile_kind_label(kind)
	if (kind == FACTION_STOCKPILE_ANYTHING)
		return "Anything"
	return capitalize(kind)

/// Returns the stockpile kind for a shown label, or null.
/proc/faction_stockpile_kind_choice(label)
	if (!istext(label))
		return null
	if (label == "Anything")
		return FACTION_STOCKPILE_ANYTHING
	var/kind = lowertext(label)
	return (kind in faction_stockpile_categories()) ? kind : null

/// Returns kind when valid, otherwise anything.
/proc/faction_stockpile_kind(kind)
	return (kind in faction_stockpile_categories()) ? kind : FACTION_STOCKPILE_ANYTHING

/// Returns the minimum number of loose units needed to post a hauling order.
/proc/faction_stockpile_haul_minimum()
	return FACTION_STOCKPILE_HAUL_MIN

/// Returns a trimmed stockpile name of at most 32 characters, or an empty string.
/proc/faction_stockpile_clean_name(value)
	if (!istext(value))
		return ""
	var/clean = trim(sanitize(value, FACTION_STOCKPILE_NAME_MAX + 1, FALSE))
	if (!istext(clean))
		return ""
	if (length(clean) > FACTION_STOCKPILE_NAME_MAX)
		clean = copytext(clean, 1, FACTION_STOCKPILE_NAME_MAX + 1)
	return clean

/// Returns the goods category of I, or null when hauling leaves it alone.
/proc/faction_stockpile_trade_category(obj/item/I)
	if (!istype(I) || QDELETED(I))
		return null
	if (istype(I, /obj/item/weapon/reagent_containers/food/drinks))
		return "drink"
	if (istype(I, /obj/item/weapon/reagent_containers/food))
		return "food"
	if (istype(I, /obj/item/clothing) || istype(I, /obj/item/stack/material/cloth) || istype(I, /obj/item/stack/material/leather))
		return "clothing and armour"
	if (istype(I, /obj/item/weapon/shield))
		return "shields"
	if (istype(I, /obj/item/weapon/flint) || istype(I, /obj/item/weapon/saw) || istype(I, /obj/item/weapon/shears) || istype(I, /obj/item/weapon/wrench) || istype(I, /obj/item/weapon/screwdriver) || istype(I, /obj/item/weapon/hammer) || istype(I, /obj/item/weapon/wirecutters) || istype(I, /obj/item/weapon/crowbar) || istype(I, /obj/item/weapon/chisel) || istype(I, /obj/item/weapon/material/hatchet) || istype(I, /obj/item/weapon/material/pickaxe) || istype(I, /obj/item/weapon/material/shovel) || istype(I, /obj/item/weapon/material/scythe))
		return "tools"
	if (istype(I, /obj/item/weapon/gun) || istype(I, /obj/item/weapon/material/sword) || istype(I, /obj/item/weapon/material/spear))
		return "weapons"
	if (istype(I, /obj/item/stack/material/iron) || istype(I, /obj/item/stack/material/bronze) || istype(I, /obj/item/stack/material/steel) || istype(I, /obj/item/stack/material/copper) || istype(I, /obj/item/stack/material/tin) || istype(I, /obj/item/stack/material/zinc) || istype(I, /obj/item/stack/material/brass) || istype(I, /obj/item/stack/material/lead) || istype(I, /obj/item/stack/material/silver) || istype(I, /obj/item/stack/material/gold) || istype(I, /obj/item/stack/material/aluminium) || istype(I, /obj/item/stack/ore))
		return "metal bars"
	if (istype(I, /obj/item/stack/material/wood) || istype(I, /obj/item/stack/material/woodplank) || istype(I, /obj/item/stack/material/bamboo) || istype(I, /obj/item/stack/material/stone) || istype(I, /obj/item/stack/material/stonebrick) || istype(I, /obj/item/stack/material/marble) || istype(I, /obj/item/stack/material/clay) || istype(I, /obj/item/stack/material/obsidian) || istype(I, /obj/item/stack/material/sandstone) || istype(I, /obj/item/stack/material/glass))
		return "stone and wood"
	return null

/// Returns TRUE when I may not be moved by hauling or work orders.
/proc/faction_stockpile_item_blocked(obj/item/I)
	if (!istype(I) || QDELETED(I) || I.anchored || I.nodrop || I.nodrop_special_check() || I.extraction_surface_source || I.magic_repo_id || I.woodwork_owner)
		return TRUE
	var/obj/item/stack/material/wood/logs = I
	if (istype(logs) && (logs.onfire || logs.splitting_in_progress))
		return TRUE
	var/obj/item/stack/material/woodplank/planks = I
	if (istype(planks) && planks.onfire)
		return TRUE
	var/obj/item/stack/ore/uranium/uranium = I
	if (istype(uranium) && (uranium.uranium_extracting || uranium.uranium_retired))
		return TRUE
	return FALSE

/// Returns how many units I counts as: a stack's amount, otherwise one.
/proc/faction_stockpile_item_units(obj/item/I)
	if (!istype(I) || QDELETED(I))
		return 0
	if (istype(I, /obj/item/stack))
		var/obj/item/stack/S = I
		if (isnum(S.amount) && S.amount == round(S.amount) && S.amount > 0)
			return S.amount
	return 1

/// Adds I to a kind-to-count list, stacks by amount.
/proc/faction_stockpile_count_item(obj/item/I, list/counts)
	if (!istype(I) || !islist(counts))
		return
	var/kind = faction_stockpile_trade_category(I) || "other"
	counts[kind] = (counts[kind] || 0) + faction_stockpile_item_units(I)

/// Returns a short text of a kind-to-count list in category order.
/proc/faction_stockpile_count_text(list/counts)
	var/list/parts = list()
	if (!islist(counts))
		return "empty"
	for (var/kind in faction_stockpile_categories())
		if (counts[kind])
			parts += "[counts[kind]] [kind]"
	if (counts["other"])
		parts += "[counts["other"]] other"
	return length(parts) ? jointext(parts, ", ") : "empty"

/// Returns TRUE when stockpile records A and B overlap.
/proc/faction_stockpile_overlaps(datum/faction_stockpile/A, datum/faction_stockpile/B)
	return A && B && A.z == B.z && A.x1 <= B.x2 && B.x1 <= A.x2 && A.y1 <= B.y2 && B.y1 <= A.y2

/// Returns the saved per-faction stockpile record lists.
/obj/map_metadata/proc/faction_stockpiles_raw()
	var/list/S = recruitment_state()
	if (!islist(S["stockpiles"]))
		S["stockpiles"] = list()
	return S["stockpiles"]

/// Returns the saved per-faction offline work records.
/obj/map_metadata/proc/faction_labour_raw()
	var/list/S = recruitment_state()
	if (!islist(S["labour"]))
		S["labour"] = list()
	return S["labour"]

/// Builds a stockpile from saved record data, or null when it is malformed.
/obj/map_metadata/proc/faction_stockpile_from_record(faction, list/data)
	if (!istext(faction) || faction == "none" || !islist(data))
		return null
	if (!istext(data["name"]) || !isnum(data["x1"]) || !isnum(data["y1"]) || !isnum(data["x2"]) || !isnum(data["y2"]) || !isnum(data["z"]))
		return null
	var/x1 = data["x1"]
	var/y1 = data["y1"]
	var/x2 = data["x2"]
	var/y2 = data["y2"]
	var/z = data["z"]
	if (x1 != round(x1) || y1 != round(y1) || x2 != round(x2) || y2 != round(y2) || z != round(z))
		return null
	if (x1 < 1 || y1 < 1 || x2 < x1 || y2 < y1 || x2 > world.maxx || y2 > world.maxy || z < 1 || z > world.maxz)
		return null
	if (x2 - x1 >= FACTION_STOCKPILE_MAX_SIDE || y2 - y1 >= FACTION_STOCKPILE_MAX_SIDE)
		return null
	var/name = faction_stockpile_clean_name(data["name"])
	if (!length(name))
		return null
	var/datum/faction_stockpile/S = new
	S.faction = faction
	S.name = name
	S.kind = faction_stockpile_kind(data["kind"])
	S.x1 = x1
	S.y1 = y1
	S.x2 = x2
	S.y2 = y2
	S.z = z
	return S

/// Repairs saved stockpile records and drops malformed or overlapping rows.
/obj/map_metadata/proc/stockpile_normalize()
	var/list/all = faction_stockpiles_raw()
	var/changed = FALSE
	for (var/faction in all.Copy())
		var/list/source = all[faction]
		if (!istext(faction) || !islist(source))
			all -= faction
			changed = TRUE
			continue
		var/list/clean = list()
		for (var/entry in source)
			if (clean.len >= FACTION_STOCKPILE_MAX_COUNT)
				changed = TRUE
				break
			var/list/data = islist(entry) ? entry : null
			var/datum/faction_stockpile/S = data ? faction_stockpile_from_record(faction, data) : null
			if (!S)
				changed = TRUE
				continue
			var/duplicate = FALSE
			for (var/list/kept in clean)
				var/datum/faction_stockpile/O = faction_stockpile_from_record(faction, kept)
				if (!O)
					continue
				if (lowertext(O.name) == lowertext(S.name) || faction_stockpile_overlaps(S, O))
					duplicate = TRUE
					break
			if (duplicate)
				changed = TRUE
				continue
			if (!islist(entry) || entry["name"] != S.name || entry["kind"] != S.kind || entry["x1"] != S.x1 || entry["y1"] != S.y1 || entry["x2"] != S.x2 || entry["y2"] != S.y2 || entry["z"] != S.z)
				changed = TRUE
			clean += list(S.to_list())
		if (clean.len != source.len)
			changed = TRUE
		if (clean.len)
			all[faction] = clean
		else
			all -= faction
	if (changed)
		faction_stockpiles_drawn = null
	return changed

/// Repairs saved offline work records.
/obj/map_metadata/proc/faction_labour_normalize()
	var/list/all = faction_labour_raw()
	for (var/faction in all.Copy())
		var/list/record = all[faction]
		if (!istext(faction) || faction == "none" || !islist(record))
			all -= faction
			continue
		var/enabled = record["enabled"]
		enabled = (enabled in list(0, 1, TRUE, FALSE)) ? (enabled ? 1 : 0) : 1
		var/list/rest = list()
		var/list/rows = record["rest"]
		var/list/roster = faction_roster(faction)
		if (islist(rows))
			for (var/house in rows)
				if (!istext(house))
					continue
				house = faction_house_of_key(house)
				if (!house || (house in rest) || !islist(roster[house]))
					continue
				rest += house
		if (enabled && !rest.len)
			all -= faction
		else
			all[faction] = list("enabled" = enabled, "rest" = rest)

/// Draws a faction's saved stockpile floor markings once after load.
/obj/map_metadata/proc/faction_stockpiles_ensure_drawn(faction)
	if (!istext(faction))
		return
	LAZYINITLIST(faction_stockpiles_drawn)
	if (faction_stockpiles_drawn[faction])
		return
	faction_stockpiles_drawn[faction] = TRUE
	for (var/datum/faction_stockpile/S in faction_stockpile_records(faction))
		S.draw()

/// Returns the faction's saved stockpiles as temporary datums.
/obj/map_metadata/proc/faction_stockpile_records(faction)
	. = list()
	if (!istext(faction) || faction == "none")
		return
	var/list/records = faction_stockpiles_raw()[faction]
	if (!islist(records))
		return
	for (var/entry in records)
		var/list/data = islist(entry) ? entry : null
		var/datum/faction_stockpile/S = data ? faction_stockpile_from_record(faction, data) : null
		if (S)
			. += S

/// Returns every faction's saved stockpiles as temporary datums.
/obj/map_metadata/proc/faction_stockpile_records_all()
	. = list()
	var/list/all = faction_stockpiles_raw()
	for (var/faction in all)
		. += faction_stockpile_records(faction)

/// Returns the faction's stockpile named name, or null.
/obj/map_metadata/proc/faction_stockpile_named(faction, name)
	if (!istext(name))
		return null
	for (var/datum/faction_stockpile/S in faction_stockpile_records(faction))
		if (S.name == name)
			return S
	return null

/// Returns the stockpile covering turf T, optionally only for faction, or null.
/obj/map_metadata/proc/faction_stockpile_at(turf/T, faction = null)
	if (!isturf(T))
		return null
	var/list/all = faction_stockpiles_raw()
	var/list/factions = faction ? list(faction) : all
	for (var/owner in factions)
		for (var/datum/faction_stockpile/S in faction_stockpile_records(owner))
			if (S.contains(T))
				return S
	return null

/// Returns TRUE when H may manage its faction's stockpiles and offline work.
/obj/map_metadata/proc/faction_stockpile_manager(mob/living/human/H)
	if (!istype(H) || H.stat == DEAD || !istext(H.civilization) || H.civilization == "none" || !(H.civilization in custom_civs))
		return FALSE
	return faction_power(H, H.civilization, "works") || faction_power(H, H.civilization, "treasury") || faction_power(H, H.civilization, "registry")

/// Returns a display name for house that never exposes its account key.
/obj/map_metadata/proc/faction_labour_house_display(house, index, list/seen)
	var/mob/living/human/sample
	if (islist(human_mob_list))
		for (var/mob/living/human/H in human_mob_list)
			if (!QDELETED(H) && H.stat != DEAD && faction_house_key(H) == house)
				sample = H
				break
	var/display = faction_house_name(house, sample)
	if (!istext(display) || !length(display) || display == "Your house")
		display = "House [index]"
	if (islist(seen))
		if (seen[display])
			display = "[display] ([index])"
		seen[display] = TRUE
	return display

/// Returns member houses for faction with their shown names and rest state.
/obj/map_metadata/proc/faction_labour_member_rows(faction)
	. = list()
	if (!istext(faction) || faction == "none")
		return
	var/list/roster = faction_roster(faction)
	var/list/seen = list()
	var/index = 0
	for (var/house in roster)
		index++
		. += list(list("house" = house, "name" = faction_labour_house_display(house, index, seen), "resting" = faction_labour_house_resting(faction, house)))

/// Returns TRUE unless the faction paused offline work orders.
/obj/map_metadata/proc/faction_labour_enabled(faction)
	var/list/record = faction_labour_raw()[faction]
	if (!islist(record))
		return TRUE
	var/enabled = record["enabled"]
	if (enabled in list(0, FALSE))
		return FALSE
	return TRUE

/// Returns TRUE when house is resting from faction work orders while away.
/obj/map_metadata/proc/faction_labour_house_resting(faction, house)
	if (!istext(faction) || !istext(house))
		return FALSE
	var/list/record = faction_labour_raw()[faction]
	var/list/rows = islist(record) ? record["rest"] : null
	if (!islist(rows))
		return FALSE
	for (var/rested in rows)
		if (faction_house_same(rested, house))
			return TRUE
	return FALSE

/// Returns why H's offline faction work must pause, or null.
/obj/map_metadata/proc/faction_labour_pause_reason(mob/living/human/H)
	if (!istype(H) || !istext(H.civilization) || H.civilization == "none" || !(H.civilization in custom_civs))
		return null
	if (!faction_labour_enabled(H.civilization))
		return "Your faction has paused offline work orders."
	var/house = faction_house_key(H)
	if (house && faction_labour_house_resting(H.civilization, house))
		return "Your house rests from faction work while you are away."
	return null

/// Sets whether the faction allows offline work orders at all.
/obj/map_metadata/proc/faction_labour_set_enabled(faction, value)
	if (!istext(faction) || faction == "none")
		return FALSE
	faction_labour_normalize()
	var/list/all = faction_labour_raw()
	var/list/record = all[faction]
	var/list/rest = (islist(record) && islist(record["rest"])) ? record["rest"].Copy() : list()
	if (value)
		if (!rest.len)
			all -= faction
		else
			all[faction] = list("enabled" = 1, "rest" = rest)
	else
		all[faction] = list("enabled" = 0, "rest" = rest)
	return TRUE

/// Sets whether house rests from offline faction work while away.
/obj/map_metadata/proc/faction_labour_set_house_rest(faction, house, rest)
	if (!istext(faction) || faction == "none" || !istext(house))
		return FALSE
	house = faction_house_of_key(house)
	if (!house || !islist(faction_roster(faction)[house]))
		return FALSE
	faction_labour_normalize()
	var/list/all = faction_labour_raw()
	var/list/record = all[faction]
	var/enabled = (islist(record) && record["enabled"] in list(0, FALSE)) ? FALSE : TRUE
	var/list/resting = (islist(record) && islist(record["rest"])) ? record["rest"].Copy() : list()
	for (var/existing in resting.Copy())
		if (faction_house_same(existing, house))
			resting -= existing
	if (rest)
		resting += house
	if (enabled && !resting.len)
		all -= faction
	else
		all[faction] = list("enabled" = enabled ? 1 : 0, "rest" = resting)
	return TRUE

/// Returns TRUE when H may change house's offline work setting.
/obj/map_metadata/proc/faction_labour_can_manage_house(mob/living/human/H, faction, house)
	if (!istype(H) || H.stat == DEAD || !istext(faction) || !istext(house) || H.civilization != faction)
		return FALSE
	if (faction_stockpile_manager(H))
		return TRUE
	return faction_house_same(faction_house_key(H), house)

/// Returns TRUE when I lies loose, outside every stockpile, with a goods kind.
/obj/map_metadata/proc/faction_stockpile_loose_item(obj/item/I)
	if (!istype(I) || !isturf(I.loc) || faction_stockpile_item_blocked(I))
		return FALSE
	if (locate(/obj/structure/table) in I.loc)
		return FALSE
	if (!faction_stockpile_trade_category(I))
		return FALSE
	for (var/datum/faction_stockpile/S in faction_stockpile_records_all())
		if (S.contains(I.loc))
			return FALSE
	return TRUE

/// Returns kind-to-count of classified loose goods on level z, outside stockpiles.
/obj/map_metadata/proc/faction_stockpile_loose_goods(faction, z)
	. = list()
	if (!istext(faction) || !isnum(z))
		return
	if (z < 1 || z > world.maxz)
		return
	var/list/all = faction_stockpile_records_all()
	for (var/turf/T in block(locate(1, 1, z), locate(world.maxx, world.maxy, z)))
		for (var/obj/item/I in T)
			if (QDELETED(I) || !isturf(I.loc) || faction_stockpile_item_blocked(I))
				continue
			if (locate(/obj/structure/table) in T)
				continue
			var/in_pile = FALSE
			for (var/datum/faction_stockpile/S in all)
				if (S.contains(I.loc))
					in_pile = TRUE
					break
			if (in_pile || !faction_stockpile_trade_category(I))
				continue
			faction_stockpile_count_item(I, .)
	return .

/// Adds a stockpile for H's faction. Returns the stockpile datum, or an error text.
/obj/map_metadata/proc/faction_stockpile_add(mob/living/human/H, name, kind, turf/T, width, height)
	if (persistence_admission_blocked())
		return "This land is saving or closing. Try again later."
	if (!faction_stockpile_manager(H))
		return "Only the faction leader or an officer with works, treasury or registry power can manage stockpiles."
	var/faction = H.civilization
	if (!isturf(T) || T.z < 1 || T.z > world.maxz)
		return "Stand on the ground where the stockpile's south-west corner should be."
	var/datum/faction_stockpile/existing = faction_stockpile_at(T)
	if (existing)
		return "That spot is already inside the [existing.name] stockpile."
	var/list/all = faction_stockpiles_raw()
	var/list/own = all[faction]
	var/own_count = islist(own) ? own.len : 0
	if (own_count >= FACTION_STOCKPILE_MAX_COUNT)
		return "Your faction already has [FACTION_STOCKPILE_MAX_COUNT] stockpiles."
	var/clean = faction_stockpile_clean_name(name)
	if (!length(clean))
		clean = "Stockpile [own_count + 1]"
	if (length(clean) > FACTION_STOCKPILE_NAME_MAX)
		clean = copytext(clean, 1, FACTION_STOCKPILE_NAME_MAX + 1)
	if (!isnum(width) || !isnum(height))
		return "Choose a width and depth from 1 to [FACTION_STOCKPILE_MAX_SIDE]."
	if (width != round(width) || height != round(height) || width < 1 || width > FACTION_STOCKPILE_MAX_SIDE || height < 1 || height > FACTION_STOCKPILE_MAX_SIDE)
		return "Choose a width and depth from 1 to [FACTION_STOCKPILE_MAX_SIDE]."
	width = round(width)
	height = round(height)
	var/list/candidate = list(
		"name" = clean,
		"kind" = faction_stockpile_kind(kind),
		"x1" = T.x,
		"y1" = T.y,
		"x2" = min(T.x + width - 1, world.maxx),
		"y2" = min(T.y + height - 1, world.maxy),
		"z" = T.z)
	var/datum/faction_stockpile/S = faction_stockpile_from_record(faction, candidate)
	if (!S)
		return "That stockpile does not fit here."
	for (var/other_faction in all)
		for (var/datum/faction_stockpile/O in faction_stockpile_records(other_faction))
			if (faction_stockpile_overlaps(S, O))
				return "That overlaps the [O.name] stockpile."
	for (var/datum/faction_stockpile/O in faction_stockpile_records(faction))
		if (lowertext(O.name) == lowertext(S.name))
			return "Your faction already has a stockpile with that name."
	if (!islist(all[faction]))
		all[faction] = list()
	all[faction] += list(S.to_list())
	if (islist(faction_stockpiles_drawn) && faction_stockpiles_drawn[faction])
		S.draw()
	else
		faction_stockpiles_ensure_drawn(faction)
	return S

/// Removes faction stockpile S. Returns TRUE on success.
/obj/map_metadata/proc/faction_stockpile_remove(mob/living/human/H, datum/faction_stockpile/S)
	if (persistence_admission_blocked())
		return FALSE
	if (!faction_stockpile_manager(H) || !istype(S) || S.faction != H.civilization)
		return FALSE
	var/list/all = faction_stockpiles_raw()
	var/list/records = all[S.faction]
	if (!islist(records))
		return FALSE
	var/removed = FALSE
	for (var/i = records.len; i >= 1; i--)
		var/list/data = islist(records[i]) ? records[i] : null
		var/datum/faction_stockpile/O = data ? faction_stockpile_from_record(S.faction, data) : null
		if (O && O.name == S.name)
			records.Cut(i, i + 1)
			removed = TRUE
			break
	if (!removed)
		return FALSE
	if (!records.len)
		all -= S.faction
	S.erase()
	var/obj/structure/noticeboard/B = faction_work_board(S.faction)
	if (B)
		B.work_orders_cancel_haul_stockpile(S.name)
	return TRUE

/// Returns the panel sections of the faction stockpile report.
/obj/map_metadata/proc/faction_stockpile_report_sections(faction, mob/living/human/viewer)
	faction_stockpiles_ensure_drawn(faction)
	var/list/records = faction_stockpile_records(faction)
	var/list/items = list()
	var/list/totals = list()
	for (var/datum/faction_stockpile/S in records)
		var/list/counts = S.count()
		for (var/kind in counts)
			totals[kind] = (totals[kind] || 0) + counts[kind]
		var/width = S.x2 - S.x1 + 1
		var/height = S.y2 - S.y1 + 1
		var/kind_label = faction_stockpile_kind_label(S.kind)
		var/where = "[S.x1], [S.y1]"
		if (viewer && S.z != viewer.z)
			where += ", level [S.z]"
		items += list(panel_item(S.name, "[kind_label], [width]x[height] at [where]: [faction_stockpile_count_text(counts)]"))
	var/list/notes = list()
	if (items.len)
		notes += "In all stockpiles: [faction_stockpile_count_text(totals)]."
	else
		notes += "Your faction has no stockpiles yet."
	var/list/loose = faction_stockpile_loose_goods(faction, viewer ? viewer.z : 1)
	notes += "Loose goods outside stockpiles on this level: [faction_stockpile_count_text(loose)]."
	return list(panel_section("Stockpiles", notes = notes, items = items, empty = "Your faction has no stockpiles yet."))

/datum/faction_stockpile_report
	var/mob/living/human/viewer
	var/faction

/datum/faction_stockpile_report/New(mob/living/human/H, faction)
	..()
	viewer = H
	src.faction = faction

/datum/faction_stockpile_report/proc/can_use_report(mob/user)
	var/mob/living/human/H = user
	return viewer && istype(H) && H == viewer && H.client && map && istext(src.faction) && (src.faction in map.custom_civs) && H.civilization == src.faction

/datum/topic_state/faction_stockpile_report/can_use_topic(var/src_object, var/mob/user)
	var/datum/faction_stockpile_report/R = src_object
	if (!istype(R) || !R.can_use_report(user))
		return STATUS_CLOSE
	return STATUS_INTERACTIVE

/datum/faction_stockpile_report/ui_actions(ui_key)
	return list()

/datum/faction_stockpile_report/ui_interact(mob/user, ui_key = "main", datum/nanoui/ui = null, force_open = TRUE)
	if (!can_use_report(user))
		return
	ui = open_panel(user, "[faction] stockpiles", 560, 520, map.faction_stockpile_report_sections(faction, user), ui_key = ui_key, ui = ui, force_open = force_open, state = /datum/topic_state/faction_stockpile_report)

/mob/living/human/verb/faction_stockpiles()
	set name = "Stockpiles"
	set category = "IC"
	set desc = "See your faction's stockpiles, mark out new ones and post hauling orders."
	if (!map || !civilization || civilization == "none" || !(civilization in map.custom_civs))
		to_chat(src, SPAN_WARNING("You are not in a faction that keeps stockpiles."))
		return
	if (stat != CONSCIOUS || !isturf(loc))
		to_chat(src, SPAN_WARNING("You must be awake and standing to look after stockpiles."))
		return
	var/manager = map.faction_stockpile_manager(src)
	var/list/choices = list("See the stocks")
	if (manager)
		choices += list("Mark out a stockpile here", "Remove the stockpile here", "Post hauling orders")
	var/choice = player_input(src, "What do you want to do with the stockpiles?", "Stockpiles", "See the stocks", "anything", choices, TRUE)
	if (!choice || QDELETED(src) || stat != CONSCIOUS)
		return
	if (choice == "See the stocks")
		var/datum/faction_stockpile_report/report = new(src, civilization)
		report.ui_interact(src)
		return
	if (!map.faction_stockpile_manager(src))
		to_chat(src, SPAN_WARNING("Only the faction leader or an officer with works, treasury or registry power can manage stockpiles."))
		return
	if (choice == "Mark out a stockpile here")
		var/turf/T = get_turf(src)
		if (!T || map.faction_stockpile_at(T))
			to_chat(src, SPAN_WARNING("Stand where the stockpile's south-west corner should be, outside any other stockpile."))
			return
		var/list/kind_choices = list("Anything")
		for (var/kind in faction_stockpile_categories())
			kind_choices += faction_stockpile_kind_label(kind)
		var/kind_choice = player_input(src, "What goes in it?", "New stockpile", "Anything", "anything", kind_choices, TRUE)
		if (!kind_choice || QDELETED(src))
			return
		var/kind = faction_stockpile_kind_choice(kind_choice)
		if (!kind)
			return
		var/width_in = player_input(src, "How wide (east from here)?", "New stockpile", 3, "num", null, TRUE)
		if (isnull(width_in) || QDELETED(src))
			return
		if (!isnum(width_in) || width_in != round(width_in) || width_in < 1 || width_in > FACTION_STOCKPILE_MAX_SIDE)
			to_chat(src, SPAN_WARNING("Width and depth must be whole numbers from 1 to [FACTION_STOCKPILE_MAX_SIDE]."))
			return
		var/height_in = player_input(src, "How deep (north from here)?", "New stockpile", 3, "num", null, TRUE)
		if (isnull(height_in) || QDELETED(src))
			return
		if (!isnum(height_in) || height_in != round(height_in) || height_in < 1 || height_in > FACTION_STOCKPILE_MAX_SIDE)
			to_chat(src, SPAN_WARNING("Width and depth must be whole numbers from 1 to [FACTION_STOCKPILE_MAX_SIDE]."))
			return
		var/default_name = kind == FACTION_STOCKPILE_ANYTHING ? "Goods" : capitalize(kind)
		var/stock_name = player_input(src, "Name it.", "New stockpile", default_name, "text", null, TRUE)
		if (isnull(stock_name) || QDELETED(src) || !isturf(T))
			return
		var/result = map.faction_stockpile_add(src, stock_name, kind, T, width_in, height_in)
		if (istext(result))
			to_chat(src, SPAN_WARNING(result))
			return
		var/datum/faction_stockpile/S = result
		to_chat(src, SPAN_NOTICE("You mark out the [S.name] stockpile."))
		return
	if (choice == "Remove the stockpile here")
		var/datum/faction_stockpile/S = map.faction_stockpile_at(get_turf(src), civilization)
		if (!S)
			to_chat(src, SPAN_WARNING("You are not standing in one of your faction's stockpiles."))
			return
		if (map.faction_stockpile_remove(src, S))
			to_chat(src, SPAN_NOTICE("The [S.name] stockpile is no more."))
		else
			to_chat(src, SPAN_WARNING("That stockpile could not be removed."))
		return
	if (choice == "Post hauling orders")
		var/obj/structure/noticeboard/B = faction_work_board(civilization)
		if (!B)
			to_chat(src, SPAN_WARNING("Your faction has no work board in this land."))
		else
			var/refusal = B.work_orders_post_hauling_refusal(src)
			if (refusal)
				to_chat(src, SPAN_WARNING(refusal))
				return
			var/posted = B.work_orders_post_hauling(src)
			if (posted)
				to_chat(src, SPAN_NOTICE("You post a hauling order on the faction work board: [posted] posted."))
			else
				to_chat(src, SPAN_NOTICE("Nothing loose needs hauling, or the work board has no room."))

/// Renames a faction in stockpile records.
/obj/map_metadata/proc/faction_stockpile_rename(old_name, new_name)
	for (var/datum/faction_stockpile/S in faction_stockpile_records(old_name))
		S.erase()
	faction_rename_assoc_key(faction_stockpiles_raw(), old_name, new_name)
	if (islist(faction_stockpiles_drawn))
		faction_stockpiles_drawn -= old_name
		faction_stockpiles_drawn -= new_name

/// Renames a faction in offline work records.
/obj/map_metadata/proc/faction_labour_rename(old_name, new_name)
	faction_rename_assoc_key(faction_labour_raw(), old_name, new_name)

#undef FACTION_STOCKPILE_MAX_SIDE
#undef FACTION_STOCKPILE_MAX_COUNT
#undef FACTION_STOCKPILE_HAUL_MIN
#undef FACTION_STOCKPILE_NAME_MAX
#undef FACTION_STOCKPILE_ANYTHING
