// Role previews for the lobby role picker: what a role's character looks like
// in its starting kit, what that kit is and what the role is good at. A
// throwaway body is given the role's real equip() once, its sprites are listed
// front and back, its kit is listed, and it is deleted in the same call. The
// window stacks the sprites itself: flattening a dressed body into one icon
// here costs about a second of server time for each side. The result is kept
// on the job per look, so the body is built once per role and look. Never saved.

// How many looks one role remembers; the oldest is dropped.
#define JOB_PREVIEW_LOOKS 8
// How deep overlays of overlays are followed.
#define JOB_PREVIEW_DEPTH 6

/// The throwaway body a role's starting kit is tried on. It never has a place on the map.
/mob/living/human/dummy/job_preview
	should_save = FALSE

// The parts of a player's saved appearance that a role's kit is drawn on. Null
// when the round or the player asks for a random body.
/// Returns the look the preview body takes from P, or null for a random one.
/proc/job_preview_look(datum/preferences/P)
	if (!P || P.be_random_body || (ticker && ticker.random_players))
		return null
	return list("gender" = P.gender, "s_tone" = P.s_tone, "h_style" = P.h_style, "f_style" = P.f_style,
		"skin" = list(P.r_skin, P.g_skin, P.b_skin), "hair" = list(P.r_hair, P.g_hair, P.b_hair),
		"facial" = list(P.r_facial, P.g_facial, P.b_facial), "eyes" = list(P.r_eyes, P.g_eyes, P.b_eyes))

/// Gives preview body H the look returned by job_preview_look().
/proc/job_preview_apply_look(mob/living/human/H, list/look)
	if (!look)
		return
	H.gender = look["gender"]
	H.s_tone = look["s_tone"]
	H.h_style = look["h_style"]
	H.f_style = look["f_style"]
	var/list/skin = look["skin"]
	H.r_skin = skin[1]
	H.g_skin = skin[2]
	H.b_skin = skin[3]
	var/list/hair = look["hair"]
	H.r_hair = hair[1]
	H.g_hair = hair[2]
	H.b_hair = hair[3]
	var/list/facial = look["facial"]
	H.r_facial = facial[1]
	H.g_facial = facial[2]
	H.b_facial = facial[3]
	var/list/eyes = look["eyes"]
	H.r_eyes = eyes[1]
	H.g_eyes = eyes[2]
	H.b_eyes = eyes[3]

// The same order getFlatIcon() draws in: underlays, the thing itself, overlays,
// each set sorted by layer, with an overlay that names no icon or state using
// its owner's. Each sprite is list(icon, state, dir, "#rrggbb" tint or null,
// pixel x, pixel y). Colour matrices and blend modes are not carried over.
/// Adds the sprites that draw A facing dir to out, bottom first.
/proc/job_preview_sprites(A, dir, list/out, deficon, defstate, tint, shift_x = 0, shift_y = 0, depth = 0)
	if (!A || depth > JOB_PREVIEW_DEPTH || A:alpha <= 0)
		return
	var/curicon = A:icon
	if (!curicon)
		curicon = deficon
	var/curstate = A:icon_state
	if (!curstate)
		curstate = defstate
	var/drawn = FALSE
	if (curicon)
		var/list/states = icon_states(curicon)
		if (curstate in states)
			drawn = TRUE
		else if ("" in states)
			curstate = ""
			drawn = TRUE
	var/own = A:color
	if (istext(own) && length(own) >= 7)
		own = lowertext(copytext(own, 1, 8))
		if (own != "#ffffff")
			tint = tint ? job_preview_multiply(tint, own) : own
	var/own_layer = A:layer
	if (!isnum(own_layer) || own_layer < 0)
		own_layer = 4
	for (var/under in job_preview_sorted(A:underlays, own_layer))
		job_preview_sprites(under, dir, out, curicon, curstate, tint, shift_x + under:pixel_x, shift_y + under:pixel_y, depth + 1)
	if (drawn)
		out += list(list(curicon, curstate, dir, tint, shift_x, shift_y))
	for (var/over in job_preview_sorted(A:overlays, own_layer))
		job_preview_sprites(over, dir, out, curicon, curstate, tint, shift_x + over:pixel_x, shift_y + over:pixel_y, depth + 1)

/// Returns two "#rrggbb" colours multiplied together.
/proc/job_preview_multiply(first, second)
	var/list/a = ReadRGB(first)
	var/list/b = ReadRGB(second)
	return lowertext(rgb(round(a[1] * b[1] / 255), round(a[2] * b[2] / 255), round(a[3] * b[3] / 255)))

// A float layer entry draws at its owner's layer, in the order it was added.
/// Returns the appearances in entries sorted by layer, lowest first.
/proc/job_preview_sorted(list/entries, owner_layer)
	var/list/sorted = list()
	if (!length(entries))
		return sorted
	var/list/layers = list()
	for (var/entry in entries)
		if (!entry)
			continue
		var/layer = entry:layer
		if (layer < 0)
			if (layer <= -1000)
				continue
			layer = owner_layer + (1 + layer) / 1000
		var/placed = FALSE
		for (var/i in 1 to length(sorted))
			if (layer < layers[i])
				sorted.Insert(i, entry)
				layers.Insert(i, layer)
				placed = TRUE
				break
		if (!placed)
			sorted += entry
			layers += layer
	return sorted

// A stat is named by the nearest of the levels roles are written with.
/// Returns the word for stat level value, or null when it is ordinary.
/proc/job_preview_stat_word(value)
	if (!isnum(value))
		return null
	if (value >= 180)
		return "outstanding"
	if (value >= 150)
		return "very high"
	if (value >= 130)
		return "high"
	if (value >= 110)
		return "good"
	if (value > 85)
		return null
	if (value > 60)
		return "low"
	return "very low"

/// Returns one gear row for item I: its name, how many, and its picture source.
/proc/job_preview_item_row(obj/item/I, count = 1)
	var/amount = count
	var/obj/item/stack/S = I
	if (istype(S) && S.amount > 1)
		amount = S.amount * count
	return list("name" = "[I.name]", "count" = amount, "icon" = list(I.icon, I.icon_state, istext(I.color) ? I.color : null))

/// Returns gear rows for everything in container, with equal things counted together.
/proc/job_preview_contents(obj/item/container)
	var/list/rows = list()
	var/list/by_key = list()
	for (var/obj/item/I in container)
		var/key = "[I.type]|[I.name]"
		var/list/row = by_key[key]
		if (row)
			row["count"] += job_preview_item_row(I)["count"]
			continue
		row = job_preview_item_row(I)
		by_key[key] = row
		rows += list(row)
	return rows

/// Returns the preview groups for what body H wears and carries.
/proc/job_preview_gear(mob/living/human/H)
	var/list/groups = list()
	var/list/worn = list()
	var/list/held = list()
	var/list/packed = list()
	var/obj/item/clothing/under/uniform = H.w_uniform
	for (var/obj/item/I in list(H.head, H.wear_mask, H.eyes, H.l_ear, H.r_ear, H.w_uniform, H.wear_suit, H.gloves, H.shoes))
		worn += list(job_preview_item_row(I))
		packed += I
	if (istype(uniform))
		for (var/obj/item/A in uniform.accessories)
			worn += list(job_preview_item_row(A))
			packed += A
	for (var/obj/item/I in list(H.shoulder, H.l_hand, H.r_hand, H.back, H.belt, H.wear_id, H.l_store, H.r_store))
		held += list(job_preview_item_row(I))
		packed += I
	if (length(worn))
		groups += list(list("title" = "Worn", "items" = worn))
	if (length(held))
		groups += list(list("title" = "Carried", "items" = held))
	for (var/obj/item/I in packed)
		// Pockets and pouches are a storage held inside the garment; a holster holds its gun directly.
		var/obj/item/holder = null
		var/obj/item/clothing/suit/storage/coat = I
		var/obj/item/clothing/accessory/storage/webbing = I
		if (istype(I, /obj/item/weapon/storage) || istype(I, /obj/item/clothing/accessory/holster))
			holder = I
		else if (istype(coat))
			holder = coat.pockets
		else if (istype(webbing))
			holder = webbing.hold
		var/list/inside = holder ? job_preview_contents(holder) : null
		if (length(inside))
			groups += list(list("title" = "In the [I.name]", "items" = inside))
	return groups

/// Returns the "stat: level" texts for this role's stats that are not ordinary, best first.
/datum/job/proc/loadout_preview_stats(mob/living/human/H)
	var/list/found = list()
	for (var/stat in H.stats)
		if (stat == "magic")
			continue
		var/value = job_stats ? job_stats[stat] : null
		if (!isnum(value))
			var/list/pair = H.stats[stat]
			value = pair[1]
		if (job_preview_stat_word(value))
			found[stat] = value
	var/list/texts = list()
	while (length(found))
		var/best = found[1]
		for (var/stat in found)
			if (found[stat] > found[best])
				best = stat
		texts += "[capitalize(best)]: [job_preview_stat_word(found[best])]"
		found -= best
	return texts

// equip() runs on a body with no client and no place, exactly as it does for a
// corpse's or an NPC's appearance. A role that fails there has no preview.
/// Builds this role's preview on a throwaway body with the given look. Returns null when it cannot be shown.
/datum/job/proc/build_loadout_preview(list/look)
	var/mob/living/human/dummy/job_preview/H = new(null)
	job_preview_apply_look(H, look)
	// The briefing equip() writes goes to the mind's notes.
	var/datum/mind/briefing = new(null)
	H.mind = briefing
	// A squad leader's seat belongs to a real player: put back whoever held it.
	var/held1 = map && squad ? map.faction1_squad_leaders[squad] : null
	var/held2 = map && squad ? map.faction2_squad_leaders[squad] : null
	var/equipped = FALSE
	try
		equipped = equip(H) ? TRUE : FALSE
	catch
		equipped = FALSE
	if (map && squad)
		if (map.faction1_squad_leaders[squad] == H)
			map.faction1_squad_leaders[squad] = held1
		if (map.faction2_squad_leaders[squad] == H)
			map.faction2_squad_leaders[squad] = held2
	var/list/built = null
	if (equipped && !QDELETED(H))
		H.force_update_limbs()
		H.update_eyes()
		H.regenerate_icons()
		var/list/views = list()
		var/list/sides = list("Front" = SOUTH, "Back" = NORTH)
		for (var/side in sides)
			var/list/sprites = list()
			job_preview_sprites(H, sides[side], sprites)
			if (length(sprites))
				views += list(list("label" = side, "sprites" = sprites))
		var/list/notes = list()
		for (var/note in briefing.notes["Role"])
			notes += strip_html_properly("[note]")
		built = list("views" = views, "groups" = job_preview_gear(H), "notes" = notes, "chips" = loadout_preview_stats(H))
	H.mind = null
	// Nothing delayed from its creation should treat the deleted body as a new arrival.
	H.persistence_restored = TRUE
	qdel(briefing)
	qdel(H)
	return built

/// Returns this role's preview for a player with preferences P, building it on first use. Null when it has none.
/datum/job/proc/loadout_preview_for(datum/preferences/P)
	if (!loadout_preview)
		return null
	var/list/look = job_preview_look(P)
	var/key = look ? md5(json_encode(look)) : "any"
	if (!islist(loadout_previews))
		loadout_previews = list()
	var/list/known = loadout_previews[key]
	if (islist(known))
		return length(known) ? known : null
	var/list/built = build_loadout_preview(look)
	if (length(loadout_previews) >= JOB_PREVIEW_LOOKS)
		loadout_previews.Cut(1, 2)
	// A role that cannot be shown is remembered as an empty list, so it is tried once.
	loadout_previews[key] = islist(built) ? built : list()
	return built

// The lobby role picker's side pane. jobs is the title to /datum/job list the
// picker's rows were built from.
/datum/picker_details/job_loadout
	var/list/jobs

/datum/picker_details/job_loadout/New(list/_jobs)
	jobs = _jobs

/datum/picker_details/job_loadout/detail_for(mob/user, list/option)
	var/datum/job/job = jobs ? jobs[option["name"]] : null
	// A title with no job behind it (a random company place) has nothing to show.
	if (!istype(job))
		return list("confirm" = "Join as [option["name"]]")
	var/list/preview = job.loadout_preview_for(user?.client?.prefs)
	var/list/detail = preview ? preview.Copy() : list()
	detail["confirm"] = "Join as [job.title]"
	return detail

#undef JOB_PREVIEW_LOOKS
