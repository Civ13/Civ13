/////////////////////////////// Item piles ///////////////////////////////
// BYOND's native menu shares its hit-testing with left click. Collapse only
// identical, superimposed appearances: putting a duplicate out of the menu
// must not remove a visible click target beside the representative.

// The item is hidden under an identical one on its tile; pile_opacity holds
// the mouse_opacity it had. Both save with the item so a loaded pile stays
// consistent (mouse_opacity itself is saved when it differs from the default).
/obj/item/var/pile_hidden = FALSE
/obj/item/var/pile_opacity = 1

// Only clickable representatives appear here. Values are the other direct items
// that the existing native hit-test pass hid behind that representative.
/turf/var/tmp/list/item_pile_labels
/turf/var/tmp/list/item_pile_label_viewers

var/global/list/item_pile_dirty_turfs = list()
var/global/item_pile_flush_pending = FALSE

#define ITEM_PILE_BATCH 500

/// Marks turf T as needing its item pile display rebuilt and schedules a flush.
/proc/item_pile_mark(turf/T)
	if (!isturf(T))
		return
	// A label attached to a departing item must not follow it into a hand.
	for (var/client/C in T.item_pile_label_viewers)
		C.clear_item_pile_images()
	item_pile_dirty_turfs[T] = TRUE
	if (item_pile_flush_pending)
		return
	item_pile_flush_pending = TRUE
	addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(item_pile_flush)), 1)

// Refreshes marked tiles a batch at a time (map loading marks thousands).
/// Rebuilds the item piles of marked turfs, up to limit per pass, rescheduling if any remain.
/proc/item_pile_flush(limit = ITEM_PILE_BATCH)
	item_pile_flush_pending = FALSE
	var/done = 0
	while (item_pile_dirty_turfs.len && (!limit || done < limit))
		var/turf/T = item_pile_dirty_turfs[item_pile_dirty_turfs.len]
		item_pile_dirty_turfs.len--
		item_pile_refresh(T)
		done++
	if (item_pile_dirty_turfs.len && !item_pile_flush_pending)
		item_pile_flush_pending = TRUE
		addtimer(CALLBACK(GLOBAL_PROC, GLOBAL_PROC_REF(item_pile_flush)), 1)

/// Returns a key string used to group visually identical items into one pile.
/proc/item_pile_key(obj/item/I)
	return "[I.type]|[I.name]|[I.invisibility]|[I.step_x]|[I.step_y]|[I.pixel_x]|[I.pixel_y]"

// Only merge candidates with precisely the same BYOND appearance, including
// direction, transforms, overlays, layer, plane and original mouse mask.
// Split obvious spatial differences by key first. If any remaining aspect
// differs, conservatively leave every item in that bucket clickable.
/// Returns the item's appearance with its original mouse mask for exact pile comparison.
/proc/item_pile_original_appearance(obj/item/I, mutable_appearance/scratch)
	if (!I.pile_hidden)
		return I.appearance
	scratch.appearance = I.appearance
	scratch.mouse_opacity = I.pile_opacity
	return scratch.appearance

/// Rebuilds how the items on turf T are grouped and displayed as piles.
/proc/item_pile_refresh(turf/T)
	if (!isturf(T))
		return
	var/list/top = list()
	var/list/appearances = list()
	var/list/mixed = list()
	var/mutable_appearance/scratch
	T.item_pile_labels = null
	for (var/obj/item/I in T) // any storey: items on another storey have another key
		if (QDELETED(I))
			continue
		if ((!I.pile_hidden && !I.mouse_opacity) || !I.alpha || I.screen_loc)
			I.pile_reveal()
			continue
		var/key = item_pile_key(I)
		if (mixed[key])
			continue
		if (I.pile_hidden && !scratch)
			scratch = new
		var/appearance = item_pile_original_appearance(I, scratch)
		if (!top[key])
			appearances[key] = appearance
		else if (appearances[key] != appearance)
			mixed[key] = TRUE
		top[key] = I
	for (var/obj/item/I in T) // any storey: items on another storey have another key
		if (QDELETED(I) || (!I.pile_hidden && !I.mouse_opacity) || !I.alpha || I.screen_loc)
			continue
		var/key = item_pile_key(I)
		if (mixed[key] || top[key] == I)
			I.pile_reveal()
			if (istype(I, /obj/item/stack) || I.heap_count > 1)
				LAZYINITLIST(T.item_pile_labels)
				T.item_pile_labels |= I
		else
			I.pile_hide()
			var/obj/item/representative = top[key]
			LAZYINITLIST(T.item_pile_labels)
			var/list/members = T.item_pile_labels[representative]
			if (!members)
				members = list()
				T.item_pile_labels[representative] = members
			members += I
	for (var/client/C in T.item_pile_label_viewers)
		C.refresh_item_pile_images()

/// Hides the item from mouse clicks while it sits inside a pile.
/obj/item/proc/pile_hide()
	if (pile_hidden)
		return
	pile_opacity = mouse_opacity
	pile_hidden = TRUE
	mouse_opacity = 0

/// Restores the item's mouse clicks after it was hidden in a pile.
/obj/item/proc/pile_reveal()
	if (!pile_hidden)
		return
	pile_hidden = FALSE
	mouse_opacity = pile_opacity || 1
	pile_opacity = initial(pile_opacity)

/obj/item/New()
	..()
	if (isturf(loc))
		item_pile_mark(loc)

/turf/Entered(atom/movable/AM, atom/old_loc)
	. = ..()
	if (istype(AM, /obj/item))
		item_pile_mark(src)

/turf/Exited(atom/movable/AM, atom/new_loc)
	. = ..()
	if (istype(AM, /obj/item))
		var/obj/item/I = AM
		I.pile_reveal() // clickable at once in a hand, bag or another tile
		item_pile_mark(src)

/// Marks the turfs an item moved between so their piles get refreshed.
/proc/item_pile_moved(atom/movable/AM, atom/origin, atom/destination)
	if (!istype(AM, /obj/item) || !(isturf(origin) || isturf(destination)))
		return
	var/obj/item/I = AM
	I.pile_reveal() // raw turf-to-turf moves also need an immediate hitbox
	item_pile_mark(origin)
	item_pile_mark(destination)

// Other raw loc changes (legacy teleports) skip Exited too.
/obj/item/pickup(mob/user)
	pile_reveal()
	..()

/obj/item/equipped(var/mob/user, var/slot)
	pile_reveal()
	..()

/obj/item/on_enter_storage(obj/item/weapon/storage/S as obj)
	pile_reveal()
	..()

// Safety net for a pile whose top item left by a raw loc change: clicking the
// tile (all its items hidden, so the click lands on the turf) re-checks it.
/turf/Click(var/location, var/control, var/params)
	item_pile_mark(src)
	return ..()

/////////////////////////////// Item selection /////////////////////////////
// This is an ordinary BYOND choice prompt, not a second interaction path.
// Show no contents of containers and no objects hidden except by pile grouping.
#define ITEM_PILE_PICK_LIMIT 100

/client/var/tmp/item_pile_prompt_open = FALSE

/// Returns TRUE when this human is able to pick from the item pile on turf site.
/mob/living/human/proc/item_pile_can_choose(turf/site)
	return client && !client.item_pile_prompt_open && client.mob == src && client.eye == src && isturf(loc) && site && z == site.z && site.Adjacent(src) && !stat && !paralysis && !stunned && !weakened && !restrained() && !in_throw_mode && !using_object && canClick()

/// Returns TRUE when H can select item I on turf site, including line-of-sight checks.
/proc/item_pile_selectable(mob/living/human/H, turf/site, obj/item/I, datum/los_context/context = null, datum/los_snapshot/snapshot = null)
	if (!(I && !QDELETED(I) && I.loc == site && I.name && I.alpha && I.invisibility <= H.see_invisible && (I.mouse_opacity || (I.pile_hidden && I.pile_opacity)) && !is_type_in_list(I, H.shouldnt_see) && I.Adjacent(H)))
		return FALSE
	return context ? context.decision_snapshot(I, snapshot, "click") != LOS_DENY : los_read_allowed(H, I, "click")

// Count only the same objects that share this native menu entry. Read live
// values because an item can move or change its appearance between pile flushes.
/// Returns the units represented by a stack, loose pile, heap or single item.
/proc/item_pile_quantity(obj/item/I)
	return (I.loose_pile_max || istype(I, /obj/item/stack)) ? I.amount : I.heap_count

/// Returns the count H can see and reach in I's native entry, or null for an uncounted name.
/proc/item_pile_count_text(mob/living/human/H, turf/site, obj/item/I, datum/los_context/context, datum/los_snapshot/snapshot, group_only = FALSE, list/overridden = null)
	if (!ishuman(H) || !isturf(H.loc) || !isturf(site) || !site.item_pile_labels || !(I in site.item_pile_labels) || H.z != site.z || !site.Adjacent(H) || (H.client && H.client.eye != H))
		return
	if (!context && CIV13_GEOMETRIC_LOS_CORE && H.client?.los_context?.eligible())
		context = H.client.los_context
		snapshot = context.capture(FALSE, site)
	if (context && (!snapshot || context.body != H || context.owner != H.client))
		return
	if (isnull(overridden) && H.client)
		overridden = item_pile_other_overrides(H.client, site)
	if (overridden?[I] || I.screen_loc || I.pile_hidden || !item_pile_selectable(H, site, I, context, snapshot))
		return
	var/objects = 1
	var/units = item_pile_quantity(I)
	var/list/members = site.item_pile_labels[I]
	if (length(members))
		var/key = item_pile_key(I)
		var/appearance = I.appearance
		var/mutable_appearance/scratch = new
		for (var/obj/item/member in members)
			if (overridden?[member] || member.screen_loc || !member.pile_hidden || !item_pile_selectable(H, site, member, context, snapshot))
				continue
			if (item_pile_key(member) != key || item_pile_original_appearance(member, scratch) != appearance)
				continue
			objects++
			units += item_pile_quantity(member)
	if (objects > 1)
		return units == objects ? "[objects] items" : "[units] units in [objects] piles"
	if (!group_only && units > 1 && !I.loose_pile_max)
		return istype(I, /obj/item/stack) ? "[units] units" : "[units] items"

/// Lists direct items on this tile whose appearance another system replaces for C.
/proc/item_pile_other_overrides(client/C, turf/site)
	// Do not replace an existing viewer-specific disguise or visibility mask.
	var/list/overridden = list()
	for (var/image/other in C.images)
		if (other.override && other.loc?.loc == site && !istype(other, /image/item_pile_label) && !(C.free_view && C.free_view.shown[other.loc]))
			overridden[other.loc] = TRUE
	return overridden

/image/item_pile_label
	var/source_appearance

// Dream Seeker uses an override image's name for its native menu. Keep the
// actual atom, mouse mask, appearance and gameplay name intact.
/// Creates a viewer-local copy with a counted native menu name and the original hit mask.
/proc/item_pile_named_image(obj/item/I, label)
	var/image/item_pile_label/shown = new(I.appearance, I)
	shown.source_appearance = I.appearance
	shown.name = "[I.name] ([label])"
	shown.pixel_x = 0
	shown.pixel_y = 0
	shown.pixel_w = 0
	shown.pixel_z = 0
	shown.appearance_flags |= RESET_ALPHA | RESET_COLOR | RESET_TRANSFORM
	shown.override = TRUE
	return shown

/client/var/tmp/datum/weakref/item_pile_pointer_origin
/client/var/tmp/turf/item_pile_pointer_site
/client/var/tmp/list/item_pile_images

/// Removes this viewer's counted item appearances.
/client/proc/clear_item_pile_images()
	var/list/before = item_pile_images
	item_pile_images = null
	for (var/obj/item/I in before)
		images -= before[I]
		if (free_view)
			free_view.show_thing(I)

/// Tracks the direct map tile under this viewer's pointer for native item menu names.
/client/proc/set_item_pile_pointer(atom/target)
	var/turf/site = isturf(target) ? target : (isturf(target?.loc) ? target.loc : null)
	item_pile_pointer_origin = site ? WEAKREF(target) : null
	if (item_pile_pointer_site == site)
		return
	clear_item_pile_images()
	if (item_pile_pointer_site?.item_pile_label_viewers)
		item_pile_pointer_site.item_pile_label_viewers -= src
		if (!length(item_pile_pointer_site.item_pile_label_viewers))
			item_pile_pointer_site.item_pile_label_viewers = null
	item_pile_pointer_site = site
	if (site)
		LAZYINITLIST(site.item_pile_label_viewers)
		site.item_pile_label_viewers |= src
		refresh_item_pile_images()

/// Refreshes counted appearances on the pointed tile using this viewer's visibility and reach.
/client/proc/refresh_item_pile_images()
	var/turf/site = item_pile_pointer_site
	var/mob/living/human/H = mob
	if (!site || !length(site.item_pile_labels) || !ishuman(H) || eye != H || !isturf(H.loc) || H.z != site.z || !site.Adjacent(H))
		clear_item_pile_images()
		return
	var/datum/los_context/context = null
	var/datum/los_snapshot/snapshot = null
	if (CIV13_GEOMETRIC_LOS_CORE && los_context?.eligible())
		context = los_context
		snapshot = context.capture(FALSE, site)
	var/list/next = list()
	var/list/overridden = item_pile_other_overrides(src, site)
	for (var/obj/item/I in site.item_pile_labels)
		var/count_text = item_pile_count_text(H, site, I, context, snapshot, overridden = overridden)
		if (!count_text)
			continue
		var/image/item_pile_label/shown = item_pile_images?[I]
		if (!shown || shown.source_appearance != I.appearance || shown.name != "[I.name] ([count_text])")
			shown = item_pile_named_image(I, count_text)
			images += shown
			if (free_view)
				free_view.stand_for(I, shown)
		next[I] = shown
	var/list/before = item_pile_images
	item_pile_images = length(next) ? next : null
	for (var/obj/item/I in before)
		if (before[I] == next[I])
			continue
		images -= before[I]
		if (free_view)
			free_view.show_thing(I)

/// Returns the list of items H can choose from on turf site, keyed by display label.
/proc/item_pile_options(mob/living/human/H, turf/site)
	var/list/options = list()
	var/datum/los_context/context = null
	var/datum/los_snapshot/snapshot = null
	var/datum/los_context/current = H.client?.los_context
	if (CIV13_GEOMETRIC_LOS_CORE && current?.eligible())
		if (current.body != H || current.owner != H.client)
			return options
		// Every candidate is a direct item on this one tile. Reuse one raw
		// capture only while building the list; the answer takes fresh sight.
		context = current
		snapshot = current.capture(FALSE, site)
		if (!snapshot)
			return options
	var/scanned = 0
	for (var/obj/item/I in storey_contents(site, H))
		if (++scanned > ITEM_PILE_PICK_LIMIT)
			break
		if (!item_pile_selectable(H, site, I, context, snapshot))
			continue
		// Native input is plain text. Prefix a number so identical names are
		// still separate choices, without inspecting writing or contents.
		var/display_name = I.name
		if (istype(I, /obj/item/stack) && I.amount > 1)
			display_name = "[display_name] ([I.amount] units)"
		options["[options.len + 1]. [display_name]"] = I
	return options

/// Returns TRUE when the options list is worth showing a choice prompt for.
/proc/item_pile_has_choice(list/options)
	if (options.len > 1)
		return TRUE
	if (!options.len)
		return FALSE
	// Its normal representative may be out of sight. Selection is still
	// useful when the sole eligible item cannot be clicked directly.
	var/obj/item/only_item = options[options[1]]
	return only_item?.pile_hidden

/// Prompts the player to pick an item from options on turf site, then returns the choice or null if cancelled or circumstances changed.
/mob/living/human/proc/item_pile_choose(turf/site, list/options)
	var/client/chooser = client
	if (chooser.item_pile_prompt_open)
		return null
	var/atom/origin = loc
	var/obj/item/held = get_active_hand()
	var/original_hand = hand
	var/original_intent = a_intent
	var/original_click = next_click
	chooser.item_pile_prompt_open = TRUE
	var/label = player_input(src, "Pick up an item, or use your held item on it.", "Items on this tile", null, "anything", options, TRUE)
	if (chooser)
		chooser.item_pile_prompt_open = FALSE
	if (!label || QDELETED(src) || client != chooser || loc != origin || hand != original_hand || held != get_active_hand() || a_intent != original_intent || !item_pile_can_choose(site))
		return null
	// A separate click made while the chooser was open still owns its clock.
	if (next_click != original_click && world.time <= next_click)
		return null
	var/obj/item/selected = options[label]
	if (!item_pile_selectable(src, site, selected) || (travel_holds && travel_hold_refuses(src, selected)))
		return null
	next_click = world.time + 1
	return selected

#undef ITEM_PILE_PICK_LIMIT

/////////////////////////////// Loose piles ///////////////////////////////
// Plain items that are not /obj/item/stack (roofing, bricks, clay blocks) can
// still gather into one counted pile: one inventory item and one menu entry.
// loose_pile_max above 0 turns it on; amount is the count and the name shows
// it. Code that used to qdel() one piece calls loose_pile_use() instead.

// Loose pile size: code/__defines/item_piles.dm

/obj/item/var/loose_pile_max = 0

/// Clamps the pile's amount and updates its name to show the count.
/obj/item/proc/loose_pile_update()
	if (!loose_pile_max)
		return
	amount = clamp(round(amount), 1, loose_pile_max)
	var/new_name = amount > 1 ? "[initial(name)] ([amount])" : initial(name)
	if (new_name != name)
		name = new_name
		if (isturf(loc))
			item_pile_mark(loc)

/// Returns TRUE when other is the same type and this pile has room for it.
/obj/item/proc/loose_pile_can_join(obj/item/other)
	return loose_pile_max && istype(other) && other != src && other.type == type && !QDELETED(src) && !QDELETED(other) && amount < loose_pile_max && storey_same_actual_floor(src, other)

// Moves as much of other into this pile as fits; returns the number moved.
/// Moves as many items as fit from other into this pile. Returns the amount moved.
/obj/item/proc/loose_pile_add(obj/item/other)
	if (!loose_pile_can_join(other))
		return 0
	var/moved = min(other.amount, loose_pile_max - amount)
	amount += moved
	other.amount -= moved
	loose_pile_update()
	if (other.amount <= 0)
		if (ismob(other.loc))
			var/mob/M = other.loc
			M.remove_from_mob(other)
		qdel(other)
	else
		other.loose_pile_update()
	return moved

// Uses count pieces (default one) and returns how many were used; the last
// piece deletes the item. A plain item without a pile is simply used up.
/// Uses count items from the pile, deleting it when emptied. Returns the amount used.
/obj/item/proc/loose_pile_use(count = 1)
	if (QDELETED(src) || count <= 0)
		return 0
	if (!loose_pile_max || amount <= count)
		. = loose_pile_max ? amount : 1
		if (ismob(loc))
			var/mob/M = loc
			M.remove_from_mob(src)
		qdel(src)
		return .
	amount -= count
	loose_pile_update()
	return count

// Dropped on a pile of the same kind, it joins that pile.
/// Merges this item into another pile on its turf, if one has room.
/obj/item/proc/loose_pile_join_here()
	if (!loose_pile_max || !isturf(loc) || QDELETED(src) || throwing)
		return
	for (var/obj/item/I in loc)
		if (I.loose_pile_add(src) && QDELETED(src))
			return

/// Called when a pile item is dropped. Schedules it to join a pile where it lands.
/obj/item/proc/loose_pile_dropped()
	if (loose_pile_max)
		addtimer(CALLBACK(src, PROC_REF(loose_pile_join_here)), 1) // after it lands

// A held pile used on more of the same gathers it, and the rest of that tile's
// pile with it. Returns TRUE when it handled the click.
/// Gathers the held item's pile into this one for user. Returns FALSE if they cannot combine.
/obj/item/proc/loose_pile_gather(obj/item/held, mob/user)
	if (!loose_pile_max || !istype(held) || held.type != type)
		return FALSE
	var/moved = held.loose_pile_add(src)
	if (isturf(loc))
		for (var/obj/item/I in loc)
			if (I.type == type)
				moved += held.loose_pile_add(I)
	if (!moved)
		to_chat(user, SPAN_WARNING("You can't carry more than [loose_pile_max] [initial(name)] in one pile."))
	else
		to_chat(user, SPAN_NOTICE("You gather \the [initial(name)]. You now hold [held.amount]."))
	return TRUE

// A pile in the other hand: take one piece off it. Returns TRUE when handled.
/// Takes one item out of this pile for user. Returns FALSE if it cannot.
/obj/item/proc/loose_pile_take_one(mob/user)
	if (!loose_pile_max || amount <= 1 || !user || user.get_inactive_hand() != src)
		return FALSE
	var/obj/item/one = new type(get_turf(user))
	amount--
	loose_pile_update()
	user.put_in_hands(one)
	to_chat(user, SPAN_NOTICE("You take one [initial(name)] from the pile."))
	return TRUE

/// Tells user how many are in the pile and how to gather or take from it.
/obj/item/proc/loose_pile_examine(mob/user)
	if (loose_pile_max && amount > 1)
		to_chat(user, "There are [amount] in the pile. Use one pile on another to gather them, or click a pile in your other hand to take one.")

// Puts count new items of path at where, filling piles already there first.
// Returns the last pile touched.
/// Spawns count items of path at where, merging loose piles where the type allows it. With floor_source, only that floor is used.
/proc/loose_pile_spawn(path, atom/where, count = 1, atom/movable/floor_source)
	if (!ispath(path, /obj/item) || count <= 0)
		return null
	var/obj/item/proto = path
	var/max = initial(proto.loose_pile_max)
	if (!max)
		var/obj/item/last
		for (var/i in 1 to count)
			last = new path(where)
			if (floor_source)
				last.loose_pile_set_floor(floor_source)
		return last
	. = null
	for (var/obj/item/I in where)
		if (count <= 0)
			break
		if (I.type != path || QDELETED(I) || I.amount >= max || (floor_source && !storey_same_actual_floor(I, floor_source)))
			continue
		var/add = min(count, max - I.amount)
		I.amount += add
		I.loose_pile_update()
		count -= add
		. = I
	while (count > 0)
		var/obj/item/P = new path(where)
		if (floor_source)
			P.loose_pile_set_floor(floor_source)
		P.amount = min(count, max)
		P.loose_pile_update()
		count -= P.amount
		. = P

/// Places a new loose item on the source's floor, including a deck aboard a flying craft.
/obj/item/proc/loose_pile_set_floor(atom/movable/source)
	var/storey = storey_of_own(source)
	if (storey)
		loft_item_put_up(storey)
	if (aloft_aboard(source))
		aloft_mark(src, source.aloft_in)
