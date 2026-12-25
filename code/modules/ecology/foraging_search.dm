// Looking around for finds while walking (docs/foraging.md, "Search mode"). It
// is meant to take the place of searching the tile underfoot (foraging.dm) and
// draws on the same patches: what is found, how much a patch has and how it
// grows back are decided there.
//
// Where a find lies follows from the place and the time of day, so walking
// back and forth or searching again brings nothing new. Only the one who
// noticed it sees it. A map may add finds of its own (forage_rubbish()).

/// How often a searcher looks about.
#define SEARCH_EVERY (1.5 SECONDS)
/// Tiles seen by someone without any skill, and the most anyone sees.
#define SEARCH_LEAST 3
#define SEARCH_MOST 11
/// Percent of tiles something lies on.
#define SEARCH_SHARE 3
/// Active server time after which finds lie elsewhere.
#define SEARCH_SHUFFLE (3 HOURS)
/// Time it takes to pick a find up.
#define SEARCH_PICK (1 SECONDS)

/mob/living/human
	/// What this person is searching for as they walk, or null.
	var/tmp/datum/forage_search/forage_search

/// Returns what lies about at T besides what grows there, as list(path = weight), or null.
/obj/map_metadata/proc/forage_rubbish(turf/T)
	return null

/// One person's search.
/datum/forage_search
	should_save = FALSE
	var/tmp/mob/living/human/owner // holder
	/// The kind of find looked for: it is seen from further away, others from nearer.
	var/focus = FORAGE_ANY
	/// "x,y" -> the find shown there.
	var/tmp/list/finds = list()
	/// "x,y" -> TRUE for tiles with nothing on them, forgotten when finds move.
	var/tmp/list/empty = list()
	var/tmp/epoch
	var/tmp/last_turf
	/// Finds picked up in this search.
	var/taken = 0

/datum/forage_search/New(mob/living/human/new_owner, new_focus)
	..()
	owner = new_owner
	if (new_focus)
		focus = new_focus
	if (owner)
		addtimer(CALLBACK(src, PROC_REF(look)), SEARCH_EVERY)

/datum/forage_search/Destroy()
	for (var/key in finds)
		qdel(finds[key])
	finds = null
	if (owner?.forage_search == src)
		owner.forage_search = null
	owner = null
	return ..()

/// Returns which stretch of time it is: finds lie elsewhere in the next.
/proc/forage_epoch()
	return round(foraging_clock() / SEARCH_SHUFFLE)

/// Returns how many tiles away the owner notices things of category now.
/datum/forage_search/proc/reach(category = null)
	var/turf/T = get_turf(owner)
	if (!T)
		return 0
	. = SEARCH_LEAST + clamp((max(owner.getStatCoeff("farming"), owner.getStatCoeff("hunting")) - 1) * 5, 0, SEARCH_MOST - SEARCH_LEAST)
	if (focus != FORAGE_ANY && category)
		. += category == focus ? 2 : -1
	var/light = T.storey_lumcount(owner)
	if (light < 0.35)
		. *= light < 0.1 ? 0.3 : 0.6
	. *= 1 - 0.4 * weather_storm_strength(T.x, T.y)
	if (owner.m_intent == "run" && last_turf != T)
		. -= 1
	return clamp(round(., 1), 1, SEARCH_MOST)

/// Returns the kind of find that lies on T as list(category, path), or null. The same for everybody, and for hours.
/proc/forage_lying(turf/T, epoch)
	var/roll = ground_hash(epoch + 7, T.x, T.y, 140)
	if (roll % 100 >= SEARCH_SHARE)
		return null
	roll = round(roll / 100)
	if (!foraging_site(T))
		var/list/rubbish = map.forage_rubbish(T)
		return length(rubbish) ? list(FORAGE_RUBBISH, forage_pick_by(rubbish, roll)) : null
	var/list/categories = foraging_categories(T)
	if (!length(categories))
		return null
	var/category = forage_pick_by(categories, roll)
	return list(category, forage_pick_by(foraging_finds(T, category), round(roll / 13)))

/// Returns the entry of the weighted list that number falls on.
/proc/forage_pick_by(list/table, number)
	var/total = 0
	for (var/key in table)
		total += table[key]
	number %= max(1, total)
	for (var/key in table)
		number -= table[key]
		if (number < 0)
			return key
	return null

/// Looks about once and comes back later, until the search is over.
/datum/forage_search/proc/look()
	if (QDELETED(src))
		return
	if (QDELETED(owner) || !owner.foraging_connected() || owner.stat == DEAD || !map?.foraging_active())
		qdel(src)
		return
	addtimer(CALLBACK(src, PROC_REF(look)), SEARCH_EVERY)
	if (owner.incapacitated(INCAPACITATION_DEFAULT) || !isturf(owner.loc))
		return
	notice()

/// Notices what lies within reach and lets go of what is far behind. Returns how many finds came into sight.
/datum/forage_search/proc/notice()
	. = 0
	var/now = forage_epoch()
	if (now != epoch)
		epoch = now
		empty.Cut()
	var/turf/here = get_turf(owner)
	var/furthest = reach(focus)
	for (var/key in finds)
		var/obj/effect/forage_find/F = finds[key]
		if (QDELETED(F) || get_dist(F, here) > furthest + 4 || F.epoch != epoch || !foraging_available(F.loc))
			finds -= key
			qdel(F)
	if (storey_of(owner))
		return // finds lie on the ground
	for (var/turf/T in view(furthest, owner))
		var/key = "[T.x],[T.y]"
		if (empty[key] || finds[key])
			continue
		var/list/lying = forage_lying(T, epoch)
		if (!lying || !lying[2])
			empty[key] = TRUE
			continue
		var/near = reach(lying[1])
		var/far = get_dist(T, here)
		if (far > near || !prob(far * 2 <= near ? 60 : 25) || !foraging_available(T))
			continue
		finds[key] = new /obj/effect/forage_find(T, src, lying[1], lying[2])
		.++
	last_turf = here
	if (. && !taken && finds.len == .)
		to_chat(owner, SPAN_NOTICE("Something catches your eye. Click it to pick it up."))

// ---------------------------------------------------------------- a find

/// Something one searcher has noticed. It has no picture of its own: its image goes to them alone.
/obj/effect/forage_find
	name = "something"
	desc = "Something you noticed while looking around."
	icon = null
	anchored = TRUE
	should_save = FALSE
	var/tmp/datum/forage_search/search
	var/tmp/category
	var/tmp/path
	var/tmp/epoch
	var/tmp/image/shown

/obj/effect/forage_find/New(loc, datum/forage_search/new_search, new_category, new_path)
	..()
	if (!new_search)
		return
	search = new_search
	category = new_category
	path = new_path
	epoch = search.epoch
	var/obj/item/thing = path
	name = initial(thing.name)
	shown = image(initial(thing.icon), src, initial(thing.icon_state), OBJ_LAYER)
	shown.appearance_flags = RESET_ALPHA | RESET_COLOR
	shown.mouse_opacity = 2
	shown.pixel_x = rand(-7, 7)
	shown.pixel_y = rand(-7, 7)
	shown.filters += filter(type = "outline", size = 1, color = "#ffe08a")
	search.owner?.client?.images += shown

/obj/effect/forage_find/Destroy()
	if (shown)
		search?.owner?.client?.images -= shown
		shown = null
	if (search?.finds)
		search.finds -= "[x],[y]"
	search = null
	return ..()

/obj/effect/forage_find/attack_hand(mob/living/human/user)
	if (!istype(user) || user != search?.owner)
		return
	take(user)

/// Picks the find up, unless somebody else has emptied the patch. Returns TRUE when user has it.
/obj/effect/forage_find/proc/take(mob/living/human/user)
	var/turf/T = loc
	var/datum/identity = persistence_admission_identity
	if (!isturf(T) || !user.Adjacent(src) || user.incapacitated(INCAPACITATION_DEFAULT) || !foraging_persistence_ready(identity))
		return FALSE
	if (!do_after(user, SEARCH_PICK, T) || QDELETED(src) || loc != T || !search)
		return FALSE
	if (QDELETED(user) || !user.foraging_connected() || !user.Adjacent(src) || user.incapacitated(INCAPACITATION_DEFAULT) || !map?.foraging_active() || (category == FORAGE_RUBBISH ? !length(map.forage_rubbish(T)) : !foraging_site(T)) || !foraging_persistence_ready(identity))
		return FALSE
	var/datum/forage_search/by = search
	if (category == FORAGE_RUBBISH)
		. = foraging_debit(T) && (ispath(path, /obj/item/stack) ? new path(T, 1) : new path(T))
	else
		. = foraging_commit(T, identity, category, category == FORAGE_SEEDS ? path : null)
	if (!.)
		to_chat(user, SPAN_NOTICE("On a closer look there is nothing worth taking."))
		by.empty["[x],[y]"] = TRUE
		qdel(src)
		return FALSE
	by.empty["[x],[y]"] = TRUE
	by.taken++
	var/obj/item/found = locate(path) in T // any storey: it was just put there
	if (found && !user.get_active_hand())
		user.put_in_active_hand(found)
	foraging_learn(user, path, T)
	qdel(src)
	return TRUE

// ---------------------------------------------------------------- turning it on and off

/// Starts looking for focus while walking, or changes what is looked for.
/mob/living/human/proc/forage_start(focus = FORAGE_ANY)
	if (!map?.foraging_active() || !foraging_connected())
		return FALSE
	if (forage_search)
		if (forage_search.focus == focus)
			return FALSE
		qdel(forage_search)
	forage_search = new(src, focus)
	to_chat(src, SPAN_NOTICE("You keep an eye on the ground as you walk. Skill in farming or hunting lets you see further; darkness, rain and running make it harder."))
	return TRUE

/// Stops looking. Returns FALSE when they were not.
/mob/living/human/proc/forage_stop()
	if (!forage_search)
		return FALSE
	var/taken = forage_search.taken
	qdel(forage_search)
	to_chat(src, SPAN_NOTICE("You stop searching. You picked up [taken || "no"] thing\s."))
	return TRUE

/// Turns looking around for finds on or off.
/mob/living/human/verb/forage_look()
	set name = "Search As You Walk"
	set category = "Crafting"
	if (!map?.foraging_active())
		to_chat(src, SPAN_WARNING("Foraging is not available on this map."))
		return
	if (!forage_stop())
		forage_start()

/// Returns the part of the foraging panel that turns the search on and off.
/mob/living/human/proc/foraging_search_rows()
	. = list("<p><b>Search as you walk.</b> Finds near you show up with a bright edge. Click one to pick it up.<br>")
	var/list/labels = foraging_labels()
	for (var/focus in foraging_focuses())
		if (forage_search?.focus == focus)
			. += "<b>\[[labels[focus]]\]</b> "
		else
			. += "<a href='byond://?src=\ref[src];forage_walk=[focus]'>[labels[focus]]</a> "
	if (forage_search)
		. += "<a href='byond://?src=\ref[src];forage_walk=stop'>Stop</a>"
	. += "</p>"

#undef SEARCH_EVERY
#undef SEARCH_LEAST
#undef SEARCH_MOST
#undef SEARCH_SHARE
#undef SEARCH_SHUFFLE
#undef SEARCH_PICK
