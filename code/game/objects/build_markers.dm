// ============================================================
// Builders' pegs (docs/build-markers.md)
// ------------------------------------------------------------
// A plan drawn on paper is marked out on the ground as pegs: one on each tile
// that has something to build, with a tag saying what. A peg builds nothing
// and stops nothing: it is not solid, a click on it goes to its tile, and it
// goes when everything it asks for stands on the tile.
//
// Nobody sees the peg object itself: it is invisible and takes no clicks.
// Its tag is an image shown only to the player who pegged the plan out (the
// ckey in its set_id) and, when they share it, to the members of their
// faction (share_civ). Other players' clients are never sent anything, so
// pegs cannot clutter the world for them. Each player may have
// BUILD_MARKER_PLAYER_MAX pegs standing; there is no world-wide limit.
//
// A peg knows only text, so it survives a save as it is:
//   wants     "kind=label;kind=label", what is still to build here, the
//             first of them shown on the tag
//   set_id    the pegs of one marking-out share it
//   set_name  what the plan is called
//   note      a note pinned to the tile
//   owner     the ckey of whoever pegged it out
//   share_civ the faction it is shown to as well, or ""
//   storey    the loft storey of its tile it marks out (loft_storeys.dm), 0 the room
//
// Whoever marks a plan out (house_plan_pegs.dm marks a house) calls
// build_marker_place() for each tile with a list of "kind=label" and pulls
// the pegs with build_markers_pull(). wall_marks.dm marks walls with no sheet. A new kind of work is a row of
// build_marker_kinds() and a line of build_marker_built().
// ============================================================

// kind = list("name" = what the kind is, "state" = the tag's icon state).
/// Returns the table of build marker kinds with their display names and icon states.
/proc/build_marker_kinds()
	var/static/list/table
	if (!table)
		table = list(
		"wall" = list("name" = "wall", "state" = "wall"),
		"door" = list("name" = "door", "state" = "door"),
		"window" = list("name" = "window", "state" = "window"),
		"pillar" = list("name" = "pillar", "state" = "pillar"),
		"stairs" = list("name" = "stairs", "state" = "stairs"),
		"ladder" = list("name" = "ladder", "state" = "ladder"),
		"floor" = list("name" = "floor", "state" = "floor"),
		"loftfloor" = list("name" = "loft floor", "state" = "floor"),
		"loftstairs" = list("name" = "loft stairs", "state" = "stairs"),
		"roof" = list("name" = "roof", "state" = "roof"),
		"runway" = list("name" = "runway tile", "state" = "floor"),
		"rail" = list("name" = "track", "state" = "rail"),
		"dig" = list("name" = "dug-out tile", "state" = "peg"),
		"shaft" = list("name" = "shaft", "state" = "peg"),
		)
		var/list/house_pieces = house_plan_pieces()
		for (var/key in house_pieces)
			var/list/P = house_pieces[key]
			if (P["kind"] == "brace")
				table["brace_[key]"] = list("name" = P["name"], "state" = "peg", "type" = P["type"])
		var/list/furniture = house_plan_furniture()
		for (var/key in furniture)
			table["furniture_[key]"] = list("name" = furniture[key]["name"], "state" = "peg", "furniture" = key)
		var/list/water_parts = waterworks_parts()
		for (var/key in water_parts)
			var/list/P = water_parts[key]
			table["waterworks_[key]"] = list("name" = P["name"], "state" = "peg", "type" = P["type"])
	return table

/// Whether work of a kind stands on a tile. Any wall answers a wall and any
/// roofing a roof: the plan says what was meant, the builder what was to hand.
/// storey is the loft storey of the tile asked about (0 the room): only what
/// stands on that storey answers (storey_of in loft_storeys.dm).
/proc/build_marker_built(kind, turf/T, storey = 0)
	if (!T)
		return FALSE
	var/list/row = build_marker_kinds()[kind]
	if (row && row["furniture"])
		return house_plan_furnished(row["furniture"], T, storey)
	if (row && row["type"])
		for (var/obj/structure/S in T) // any storey: the storey is checked below
			if (S.type == row["type"] && !QDELETED(S) && S.storey_fitting == storey)
				return TRUE
		return FALSE
	if (storey)
		return build_marker_built_on_storey(kind, T, storey)
	switch (kind)
		if ("loftstairs")
			for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
				if (S.from_storey == 0 && !QDELETED(S))
					return TRUE
			return FALSE
		if ("wall")
			if (istype(T, /turf/wall))
				return TRUE
			for (var/obj/covers/C in T)
				if (C.wall && !C.incomplete && !QDELETED(C))
					return TRUE
		if ("door")
			return storey_locate_at(/obj/structure/simple_door, T, 0) ? TRUE : FALSE
		if ("window")
			return (storey_locate_at(/obj/structure/window_frame, T, 0) || storey_locate_at(/obj/structure/window, T, 0)) ? TRUE : FALSE
		if ("pillar")
			return (storey_locate_at(/obj/structure/roof_support, T, 0) || storey_locate_at(/obj/structure/mine_support, T, 0)) ? TRUE : FALSE
		if ("stairs")
			for (var/obj/covers/C in T)
				if (C.stairs && !QDELETED(C))
					return TRUE
			// Where houses go up in storeys, loft stairs are the stairs to build (storey_levels_retired.dm).
			for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
				if (S.from_storey == 0 && S.storey == 1 && !QDELETED(S))
					return TRUE
		if ("ladder")
			return (locate(/obj/structure/multiz/ladder) in T) ? TRUE : FALSE // any storey: a ladder holds the whole tile
		if ("floor")
			// The upper face of the ceiling below is the storey's own floor,
			// not a floor laid on it.
			for (var/obj/covers/C in T)
				if (!C.wall && !C.stairs && !C.incomplete && !C.building_pair_id && !QDELETED(C))
					return TRUE
		if ("roof")
			return (locate(/obj/roof) in T) ? TRUE : FALSE
		if ("dig")
			// Rock and cave-in rubble are still to dig.
			return istype(T, /turf/floor) && !istype(T, /turf/floor/dirt/underground) && !T.density && !dug_underground_unformed(T)
		if ("shaft")
			return (locate(/obj/structure/multiz) in T) ? TRUE : FALSE // any storey: a ladder holds the whole tile
		if ("runway")
			return !!aircraft_runway_at(T)
		if ("rail")
			// Finished track only: loose sleepers are /obj/structure/rail_bed.
			return (storey_locate_at(/obj/structure/rails, T, storey)) ? TRUE : FALSE
	return FALSE

/// Whether work of a kind stands on loft storey storey of T.
/proc/build_marker_built_on_storey(kind, turf/T, storey)
	switch (kind)
		if ("wall")
			for (var/obj/structure/loft/L in T)
				if (L.blocks && L.storey == storey && !QDELETED(L))
					return TRUE
		if ("loftfloor")
			for (var/obj/structure/loft/L in T)
				if (!L.blocks && L.storey == storey && !QDELETED(L))
					return TRUE
		if ("stairs", "loftstairs")
			for (var/obj/structure/loft_stairs/S in T) // any storey: the storey is checked below
				if (S.from_storey == storey && !QDELETED(S))
					return TRUE
		if ("door")
			for (var/obj/structure/simple_door/D in T) // any storey: the storey is checked below
				if (D.storey_fitting == storey && !QDELETED(D))
					return TRUE
		if ("window")
			for (var/obj/structure/S in T) // any storey: the storey is checked below
				if ((istype(S, /obj/structure/window_frame) || istype(S, /obj/structure/window)) && S.storey_fitting == storey && !QDELETED(S))
					return TRUE
		if ("pillar")
			for (var/obj/structure/S in T) // any storey: the storey is checked below
				if ((istype(S, /obj/structure/roof_support) || istype(S, /obj/structure/mine_support)) && S.storey_fitting == storey && !QDELETED(S))
					return TRUE
	return FALSE

/// Whether a tile is somewhere to drive a peg: the ground, or a floor over
/// open air (an upper storey's floor lies on the open tile).
/proc/build_marker_ground(turf/T)
	return isturf(T) && (!building_open_turf(T) || (locate(/obj/covers) in T))

/// Every peg standing in the world. A proc with a static list, not a global:
/// the world's global initialiser has no room to spare.
/proc/build_marker_registry()
	var/static/list/standing
	if(!standing)
		standing = list()
	return standing

/// Returns the live build markers belonging to set_id.
/proc/build_markers_of(set_id)
	. = list()
	if (!length(set_id))
		return
	for (var/obj/effect/build_marker/M in build_marker_registry())
		if (M.set_id == set_id && !QDELETED(M))
			. += M

/// Pulls the pegs of a marking-out, on one level when z is given and one loft storey of it when storey is. Returns how many.
/proc/build_markers_pull(set_id, z = 0, storey = null)
	. = 0
	for (var/obj/effect/build_marker/M in build_markers_of(set_id))
		if (z && M.z != z)
			continue
		if (!isnull(storey) && M.storey != storey)
			continue
		qdel(M)
		.++

/// Returns the build marker of set_id on turf T (on loft storey storey), or null when there is none.
/proc/build_marker_at(turf/T, set_id, storey = 0)
	for (var/obj/effect/build_marker/M in T) // any storey: the storey is checked below
		if (M.set_id == set_id && M.storey == storey && !QDELETED(M))
			return M
	return null

/// Drives a peg into a tile asking for wants (a list of "kind=label"), less
/// whatever already stands there. A peg of the same marking-out on the tile is
/// replaced. Returns the peg, or null when nothing is left to ask for and no
/// note is pinned, or when the world holds its fill of pegs.
/proc/build_marker_place(turf/T, list/wants, set_id, set_name, note, storey = 0)
	if (!isturf(T) || !length(set_id))
		return null
	var/obj/effect/build_marker/old = build_marker_at(T, set_id, storey)
	var/old_share = (old ? old.share_civ : build_markers_shared_with(set_id)) || faction_plan_shared_with(set_id)
	if (old)
		qdel(old)
	var/list/kinds = build_marker_kinds()
	var/list/left = list()
	for (var/want in wants)
		var/kind = build_marker_want_kind(want)
		if (kinds[kind] && !build_marker_built(kind, T, storey))
			left += want
	if (!left.len && !length(note))
		return null
	var/owner = build_marker_set_owner(set_id)
	if (build_markers_full(owner))
		return null
	var/obj/effect/build_marker/M = new(T)
	M.storey = storey
	M.wants = jointext(left, ";")
	M.set_id = set_id
	M.set_name = set_name
	M.note = note ? "[note]" : ""
	M.owner = owner
	M.share_civ = old_share
	M.counted()
	M.update_tag()
	M.show()
	return M

/// Whose pegs H drives and sees: their ckey, or for somebody playing from Discord, who has no client, the account their character belongs to.
/proc/build_marker_key(mob/H)
	if (!H)
		return ""
	if (H.ckey)
		return H.ckey
	var/mob/living/human/person = H
	return istype(person) && istext(person.persistence_owner_ckey) ? ckey(owner_key_account(person.persistence_owner_ckey)) : ""

/// Whether H is shown a peg: their own, or one shared with their faction.
/proc/build_marker_shown_to(obj/effect/build_marker/M, mob/living/human/H, key = build_marker_key(H))
	if (length(M.owner) && M.owner == key)
		return TRUE
	return length(M.share_civ) && istype(H) && H.stat != DEAD && H.civilization == M.share_civ

/// The ckey in a set_id ("house-<ckey>-<time>-<n>"), or "" for one with none.
/proc/build_marker_set_owner(set_id)
	var/list/parts = splittext("[set_id]", "-")
	return parts.len >= 4 ? ckey(parts[2]) : ""

/// How many pegs each player has standing: ckey = count.
/proc/build_marker_owner_counts()
	var/static/list/counts
	if(!counts)
		counts = list()
	return counts

/// Whether a player already has their fill of pegs standing.
/proc/build_markers_full(owner)
	return length(owner) && build_marker_owner_counts()[owner] >= BUILD_MARKER_PLAYER_MAX

/// The clients a marking-out's pegs are shown to: whoever pegged it out, and
/// the members of the faction it is shared with.
/proc/build_marker_viewers(owner, share_civ)
	. = list()
	if (!length(owner))
		return
	for (var/client/C in clients)
		if (C.ckey == owner)
			. += C
		else if (length(share_civ) && ishuman(C.mob))
			var/mob/living/human/H = C.mob
			if (H.stat != DEAD && H.civilization == share_civ)
				. += C

/// The clients each marking-out is shown to now: set_id = list of clients.
/proc/build_marker_shown()
	var/static/list/shown
	if(!shown)
		shown = list()
	return shown

/// Shows each marking-out to the clients that should see it and hides it from
/// the rest: whoever just logged in, joined or left the faction, or logged out.
/proc/build_markers_refresh()
	var/list/sets = list()
	for (var/obj/effect/build_marker/M in build_marker_registry())
		if (QDELETED(M))
			continue
		if (!sets[M.set_id])
			sets[M.set_id] = list()
		sets[M.set_id] += M
	var/list/shown = build_marker_shown()
	for (var/set_id in shown.Copy())
		if (!sets[set_id])
			shown -= set_id
	for (var/set_id in sets)
		var/list/pegs = sets[set_id]
		var/obj/effect/build_marker/first = pegs[1]
		var/list/want = build_marker_viewers(first.owner, first.share_civ)
		var/list/had = shown[set_id] || list()
		for (var/client/C in had - want)
			for (var/obj/effect/build_marker/M in pegs)
				C.images -= M.tag_image
		for (var/client/C in want - had)
			for (var/obj/effect/build_marker/M in pegs)
				if (M.tag_image)
					C.images |= M.tag_image
		shown[set_id] = want

/// Shares a marking-out with a faction (civ), or with nobody ("").
/proc/build_markers_share(set_id, civ)
	. = 0
	for (var/obj/effect/build_marker/M in build_markers_of(set_id))
		M.share_civ = civ ? "[civ]" : ""
		.++
	build_markers_refresh()

/// The faction a marking-out is shared with, or "".
/proc/build_markers_shared_with(set_id)
	for (var/obj/effect/build_marker/M in build_markers_of(set_id))
		return M.share_civ
	return ""

/// Returns the kind part of a marker want string such as kind=label.
/proc/build_marker_want_kind(want)
	var/cut = findtext(want, "=")
	return cut ? copytext(want, 1, cut) : want

/// Returns the label of a marker want string, falling back to the kind's display name.
/proc/build_marker_want_label(want)
	var/cut = findtext(want, "=")
	if (cut && cut < length(want))
		return copytext(want, cut + 1)
	var/list/row = build_marker_kinds()[build_marker_want_kind(want)]
	return row ? row["name"] : "something"

/// The picture of a piece given its row of house_plan_pieces(), as list(icon, icon state), or null.
/proc/build_marker_picture(list/row)
	var/obj/path = row ? row["type"] : null
	if (!ispath(path, /obj))
		return null
	if (ispath(path, /obj/structure/simple_door)) // a door takes its look from its material when it is made
		var/obj/structure/simple_door/D = path
		return list(initial(D.icon), "[initial(D.material)]")
	return list(initial(path.icon), initial(path.icon_state))

/// An amount of a recipe's material as players name it: 5 of "/material/wood/soft/" is "5 planks".
/proc/build_marker_material(text, units)
	var/material/M = text2path(copytext(text, 1, length(text)))
	if (!ispath(M, /material))
		return "[units] [text]"
	var/called = initial(M.display_name) || initial(M.name)
	var/piece = units == 1 ? initial(M.sheet_singular_name) : initial(M.sheet_plural_name)
	if (!piece || piece == "sheet" || piece == "sheets")
		return "[units] [called]"
	return initial(M.sheet_singular_name) == "block" ? "[units] [called] [piece]" : "[units] [piece]"

/// The recipe that makes result, as list(name, units, material), from H's own crafting list, or null.
/proc/build_marker_recipe(mob/living/human/H, result)
	var/static/list/found
	if (!found)
		found = list()
	var/catalog = crafting_catalog_key(H)
	var/key = "[catalog]|[result]"
	if (!(key in found))
		found[key] = null
		for (var/list/line in craftlist_lists[catalog])
			if (line.len >= 4 && line[3] == "[result]")
				found[key] = list(line[2], build_marker_material(line[1], text2num(line[4])))
				break
	return found[key]

/// The next thing to do by hand for want on storey of T, such as "craft a door (5 planks)", or null when no recipe makes it. With no T it is the first step.
/proc/build_marker_next_step(mob/living/human/H, want, turf/T, storey = 0)
	var/list/row = away_build_row(want, storey)
	if (!istype(H) || !row || !row["type"])
		return null
	var/result = away_build_result(row)
	if (T && !storey && build_marker_want_kind(want) == "wall")
		if (T.density)
			return "clear the [T.name]"
		var/obj/covers/half = away_half_built(T)
		if (istype(half, /obj/covers/wood_wall/log_build))
			var/obj/covers/wood_wall/log_build/L = half
			return "add a log to the [half.name] ([L.stage] laid so far)"
		if (istype(half, /obj/covers/cement_wall/incomplete))
			return "add cement bricks to the [half.name]"
		if (half)
			return "finish the [half.name]"
	if (result == /obj/covers/cement_wall)
		return "use cement bricks in your hand"
	var/list/recipe = build_marker_recipe(H, result)
	return recipe ? "craft \a [recipe[1]] ([recipe[2]])" : null

/// What the pegs H can see on T ask for, for the label under the pointer, or null.
/proc/build_marker_label(mob/living/human/H, turf/T)
	if (!istype(H) || !isturf(T))
		return null
	for (var/obj/effect/build_marker/M in T) // any storey: the storey is checked below
		if (QDELETED(M) || M.storey != storey_of(H) || !length(M.wants) || !build_marker_shown_to(M, H))
			continue
		var/want = M.want_list()[1]
		var/step = build_marker_next_step(H, want, T, M.storey)
		return "[build_marker_want_label(want)][step ? ": [step]" : ""]"
	return null

/// Tells somebody who looks at a pegged tile what it is marked for and what to do next.
/proc/build_marker_examine(mob/user, turf/T)
	var/mob/living/human/H = user
	if (!istype(H) || !isturf(T))
		return
	for (var/obj/effect/build_marker/M in T) // any storey: the storey is checked below
		if (QDELETED(M) || M.storey != storey_of(H) || !build_marker_shown_to(M, H))
			continue
		M.look()
		if (QDELETED(M))
			continue
		if (length(M.wants))
			var/step = build_marker_next_step(H, M.want_list()[1], T, M.storey)
			to_chat(H, SPAN_NOTICE("Marked out here: [M.wants_text()].[step ? " Next step: [step]." : ""]"))
		if (length(M.note))
			to_chat(H, "<i>Note:</i> [M.note]")

/// What the pegs of a marking-out still ask for: label = how many.
/proc/build_markers_left(set_id)
	. = list()
	for (var/obj/effect/build_marker/M in build_markers_of(set_id))
		M.look()
		if (QDELETED(M))
			continue
		for (var/want in M.want_list())
			.[build_marker_want_label(want)]++

/// Looks at every peg in turn while any stands, and pulls those whose work is done.
/proc/build_marker_sweep()
	var/static/running = FALSE
	if (running)
		return
	running = TRUE
	spawn (BUILD_MARKER_SWEEP)
		var/list/standing = build_marker_registry()
		while (standing.len)
			build_markers_refresh()
			var/looked = 0
			for (var/obj/effect/build_marker/M in standing.Copy())
				if (!QDELETED(M))
					M.look()
				if (++looked % BUILD_MARKER_BATCH == 0)
					sleep(1)
			faction_plans_count_touched()
			sleep(BUILD_MARKER_SWEEP)
		build_markers_refresh()
		faction_plans_count_touched()
		running = FALSE

/obj/effect/build_marker
	name = "builder's peg"
	desc = "A peg driven into the ground with string run round the tile."
	icon = 'icons/obj/build_markers.dmi'
	icon_state = "peg"
	anchored = TRUE
	density = FALSE
	opacity = FALSE
	invisibility = 101 // only its tag image is seen, and only by its owner
	mouse_opacity = 0
	layer = 2.15 // on the floor, under whatever is built on the tile
	map_storage_saved_vars = "icon_state;name;wants;set_id;set_name;note;owner;share_civ;storey"
	var/wants = ""
	var/set_id = ""
	var/set_name = ""
	var/note = ""
	var/owner = ""
	var/share_civ = ""
	var/storey = 0
	var/tmp/image/tag_image = null
	var/tmp/counted = FALSE

/obj/effect/build_marker/New()
	..()
	var/list/standing = build_marker_registry()
	standing |= src
	build_marker_sweep()

/obj/effect/build_marker/after_load()
	..()
	counted()
	update_tag()
	show()

/obj/effect/build_marker/Destroy()
	var/list/standing = build_marker_registry()
	standing -= src
	if (counted && length(owner))
		var/list/counts = build_marker_owner_counts()
		counts[owner] = max(0, counts[owner] - 1)
		if (!counts[owner])
			counts -= owner
	var/list/viewers = build_marker_shown()[set_id]
	if (tag_image)
		for (var/client/C in viewers)
			C.images -= tag_image
		tag_image.loc = null
		tag_image = null
	return ..()

/// Counts the peg against its owner's fill, once.
/obj/effect/build_marker/proc/counted()
	if (counted || !length(owner))
		return
	counted = TRUE
	var/list/counts = build_marker_owner_counts()
	counts[owner]++

/// Shows the tag to the clients that already see this marking-out; a new
/// marking-out is shown to its owner at once.
/obj/effect/build_marker/proc/show()
	if (!tag_image || !isturf(loc))
		return
	var/list/shown = build_marker_shown()
	if (!(set_id in shown))
		shown[set_id] = build_marker_viewers(owner, share_civ)
	for (var/client/C in shown[set_id])
		C.images |= tag_image

/// Returns the list of items this marker still wants.
/obj/effect/build_marker/proc/want_list()
	return length(wants) ? splittext(wants, ";") : list()

/// Updates the marker's icon and name from the first item it still wants.
/obj/effect/build_marker/proc/update_tag()
	var/list/left = want_list()
	var/list/kinds = build_marker_kinds()
	if (left.len)
		var/list/row = kinds[build_marker_want_kind(left[1])]
		icon_state = row ? row["state"] : "peg"
		name = "peg ([build_marker_want_label(left[1])])"
	else
		icon_state = length(note) ? "note" : "peg"
		name = length(note) ? "peg (note)" : initial(name)
	if (!isturf(loc))
		return
	if (!tag_image)
		tag_image = image(icon, loc, icon_state, layer)
		tag_image.plane = plane
		tag_image.mouse_opacity = 0
	else
		tag_image.icon_state = icon_state
	// The piece itself, faint under the string: walls, doors, windows and pillars.
	tag_image.underlays.Cut()
	if (left.len && (build_marker_want_kind(left[1]) in list("wall", "door", "window", "pillar")))
		var/list/look = build_marker_picture(away_build_row(left[1], storey))
		if (look)
			var/image/faint = image(look[1], look[2])
			faint.alpha = BUILD_MARKER_PICTURE_ALPHA
			tag_image.underlays += faint
	// A peg of a loft storey is shown lifted off the floor, higher for each storey up.
	tag_image.pixel_y = min(max(storey, 0), 3) * 5

/// Strikes off what now stands on the tile; the peg goes with its last want
/// unless a note is pinned to it, and goes when its floor does.
/obj/effect/build_marker/proc/look()
	var/turf/T = loc
	if (!isturf(T) || !build_marker_ground(T))
		qdel(src)
		return
	var/list/left = list()
	var/changed = FALSE
	for (var/want in want_list())
		if (build_marker_built(build_marker_want_kind(want), T, storey))
			changed = TRUE
		else
			left += want
	if (!changed)
		return
	faction_plan_touch(set_id) // faction_plans.dm
	if (!left.len && !length(note))
		qdel(src)
		return
	wants = jointext(left, ";")
	update_tag()

/// Returns the wanted items as readable text.
/obj/effect/build_marker/proc/wants_text()
	var/list/labels = list()
	for (var/want in want_list())
		var/label = build_marker_want_label(want)
		labels += copytext(label, length(label)) == "s" ? label : "\a [label]"
	return english_list(labels)

/obj/effect/build_marker/examine(mob/user, distance)
	..()
	look()
	if (QDELETED(src))
		to_chat(user, "Everything it asked for is built: the peg comes loose.")
		return
	if (length(set_name))
		to_chat(user, "It marks out <b>[set_name]</b>[storey > 0 ? ", up on the loft" : ""].")
	if (length(wants))
		to_chat(user, "Still to build on this tile: [wants_text()].")
	if (length(note))
		to_chat(user, "<i>Note:</i> [note]")

/// A peg never takes a click meant for its tile: only examining (shift) and
/// pulling (alt) reach the peg itself.
/obj/effect/build_marker/Click(location, control, params)
	var/list/modifiers = params2list(params)
	if (modifiers["shift"] || modifiers["alt"] || !isturf(loc))
		return ..()
	var/turf/T = loc
	return T.Click(location, control, params)
