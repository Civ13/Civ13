// Fallback elapsed server time for maps without an active seasonal cycle.
#define ABANDONED_ITEM_WARNING (6 * 60 * 60 * 10)
#define ABANDONED_ITEM_LIFETIME (12 * 60 * 60 * 10)
#define ABANDONED_ITEM_SEASON_WARNING 2
#define ABANDONED_ITEM_SEASON_LIFETIME 4
#define ABANDONED_ITEM_BATCH 256
// Longest gap between looks at one candidate, so storage and seasons are noticed.
#define ABANDONED_ITEM_RECHECK (30 * 60 * 10)

var/global/abandonment_season_changes = 0

/obj/map_metadata
	var/abandonment_season_cycle = FALSE
	var/abandonment_season_autonomous = FALSE

/// Returns TRUE when abandonment is counted in season changes, not real time.
/obj/map_metadata/proc/abandonment_uses_seasons()
	if (!abandonment_season_cycle)
		return FALSE
	if (abandonment_season_autonomous)
		return TRUE
	return config && config.seasons_on && season_is_temperate()

/// Returns whether a decay pass should advance abandoned item age: advance_decay if set, otherwise TRUE unless the pass is forced.
/proc/season_decay_requested(force, advance_decay)
	// Natural cycles age debris. Forced calls preserve it unless explicitly opted in.
	return isnull(advance_decay) ? !force : advance_decay

/// Records a season change for abandonment and construction decay, advancing decay when asked.
/obj/map_metadata/proc/record_abandonment_season_change(advance_decay = TRUE)
	if (advance_decay && src == map)
		abandonment_season_changes++
	record_construction_season_change(advance_decay)

/// Returns TRUE when this item's abandonment is counted in seasons on the current map.
/obj/item/proc/abandonment_uses_seasons()
	if (!map)
		return FALSE
	return map.abandonment_uses_seasons()

// Candidates wake only when their deadline or recheck is due. Lazy: no
// eager global list (global init limit).
var/global/datum/deadline_queue/abandoned_items

/// Returns the abandoned item deadline queue, creating it on first use.
/proc/abandoned_item_queue()
	if (!abandoned_items)
		abandoned_items = new /datum/deadline_queue(60 SECONDS)
	return abandoned_items

/obj/item
	// Explicit opt-in. Do not enable at the item root or broad useful-gear parents.
	var/abandonment_decay = FALSE
	var/tmp/abandonment_season_since = null
	var/tmp/abandonment_seasonal = FALSE
	var/tmp/abandonment_index = 0 // TRUE while queued
	var/tmp/abandonment_since = null
	var/tmp/abandonment_location = null // ref text, never a retained location datum

/obj/item/trash
	abandonment_decay = TRUE
/obj/item/trash/money
	abandonment_decay = FALSE
/obj/item/trash/tray
	abandonment_decay = FALSE
/obj/item/trash/candle
	abandonment_decay = FALSE

/obj/item/ammo_casing
	abandonment_decay = TRUE

/obj/item/ammo_casing/is_abandonment_waste()
	// Arrows/bolts/balls are recoverable ammunition, even without a loaded BB.
	return abandonment_decay && spent_icon && !BB

/// Returns TRUE when this item is waste that decays when abandoned.
/obj/item/proc/is_abandonment_waste()
	return abandonment_decay

/// Adds the item to the abandoned item list if it can decay.
/obj/item/proc/register_abandoned_item()
	if (!is_abandonment_waste() || gcDestroyed || abandonment_index)
		return
	abandonment_index = TRUE
	reset_abandonment()

/// Removes the item from the abandoned item list.
/obj/item/proc/unregister_abandoned_item()
	if (!abandonment_index)
		return
	if (abandoned_items)
		abandoned_items.cancel(src)
	abandonment_index = 0
	abandonment_since = null
	abandonment_season_since = null
	abandonment_seasonal = FALSE
	abandonment_location = null

/// Clears the item's abandonment timers and location, and asks for a fresh look on the next pass.
/obj/item/proc/reset_abandonment()
	abandonment_since = null
	abandonment_season_since = null
	abandonment_seasonal = FALSE
	abandonment_location = null
	if (abandonment_index)
		abandoned_item_queue().schedule(src, 0)

/// Returns the world.time of the next look this candidate needs: its expiry, or a recheck for storage and season changes.
/obj/item/proc/abandonment_next_check(now)
	. = now + ABANDONED_ITEM_RECHECK
	if (!isnull(abandonment_since) && !abandonment_seasonal)
		. = min(., abandonment_since + ABANDONED_ITEM_LIFETIME)

/obj/item/Del()
	unregister_abandoned_item()
	return ..()

/obj/item/Move()
	. = ..()
	if (.)
		reset_abandonment()

/obj/item/forceMove(atom/destination, special_event)
	. = ..()
	if (.)
		reset_abandonment()

/obj/item/persistence_runtime_var(key)
	// Constructor/Life-owned UI graphs must not be overwritten by the null
	// references used for unsaved /datum/action entries, including legacy saves.
	if (key == "actions" || key == "action")
		return TRUE
	if (key == "abandonment_index" || key == "abandonment_since" || key == "abandonment_location" || key == "abandonment_season_since" || key == "abandonment_seasonal")
		return TRUE
	return ..()

/obj/item/after_load()
	..()
	loft_item_loaded() // loft_storeys.dm: keep loft/basement items on their storey after load
	if (isturf(loc))
		item_pile_mark(loc) // its pile state is read back after New() marked the tile (item_piles.dm)
	// A restored item always gets a fresh recovery window. No prior world.time
	// or scheduler slot is meaningful in this runtime.
	reset_abandonment()
	register_abandoned_item()
	arcane_enchant_loaded() // arcane_enchant.dm
	divine_relic_loaded() // divine_relics.dm

/// Returns TRUE when the item is protected from abandonment decay, such as when held, stored or anchored.
/obj/item/proc/abandonment_protected()
	if (anchored || nodrop || abstract || contents.len || pulledby || throwing)
		return TRUE
	var/atom/container = loc
	for (var/depth = 1, depth <= 64, depth++)
		if (!container || container.gcDestroyed)
			return TRUE // nullspace/pending deletion is never a disposal target
		if (ismob(container))
			return TRUE // direct, nested and equipped inventories, including corpses
		if (isturf(container))
			return FALSE
		if (istype(container, /obj/item/weapon/storage))
			return TRUE
		else if (istype(src, /obj/item/ammo_casing) && (istype(container, /obj/item/ammo_magazine) || istype(container, /obj/item/weapon/gun)))
			return TRUE // Native ammunition storage/chambers preserve spent cases.
		else if (istype(container, /obj/structure/closet))
			var/obj/structure/closet/C = container
			if (!C.opened)
				return TRUE
		// Arbitrary objects and fake containers do not confer storage.
		container = container.loc
	return TRUE // pathological containment depth: conservative, bounded traversal

/// Checks whether the item has been abandoned long enough at time now. Returns TRUE when it should be disposed.
/obj/item/proc/check_abandonment(now)
	if (gcDestroyed)
		unregister_abandoned_item()
		return FALSE
	if (!is_abandonment_waste())
		unregister_abandoned_item()
		return FALSE
	if (abandonment_protected())
		reset_abandonment()
		return FALSE
	var/seasonal = abandonment_uses_seasons()
	var/location_key = "\ref[loc]"
	if (isnull(abandonment_since) || abandonment_location != location_key || now < abandonment_since || seasonal != abandonment_seasonal || (seasonal && abandonment_season_changes < abandonment_season_since))
		abandonment_seasonal = seasonal
		abandonment_season_since = abandonment_season_changes
		abandonment_since = now
		abandonment_location = location_key
		return FALSE
	if (seasonal ? abandonment_season_changes - abandonment_season_since >= ABANDONED_ITEM_SEASON_LIFETIME : now - abandonment_since >= ABANDONED_ITEM_LIFETIME)
		// No sleep between final eligibility check and qdel. Never delete children.
		qdel(src)
		return TRUE
	return FALSE

/// Returns the examine text warning that the item will crumble away, or an empty string.
/obj/item/proc/abandonment_notice()
	if (isnull(abandonment_since) || abandonment_location != "\ref[loc]" || !is_abandonment_waste() || abandonment_protected() || abandonment_seasonal != abandonment_uses_seasons())
		return ""
	if (abandonment_seasonal)
		if (abandonment_season_changes - abandonment_season_since >= ABANDONED_ITEM_SEASON_WARNING)
			return " It is badly weathered and will crumble away after four season changes of abandonment. Pick it up or store it to preserve it."
	else if (world.time - abandonment_since >= ABANDONED_ITEM_WARNING)
		return " It is badly weathered and will crumble away after 12 hours of abandonment. Pick it up or store it to preserve it."
	return ""

/process/abandoned_items/setup()
	name = "abandoned item decay"
	schedule_interval = 30 SECONDS
	start_delay = 10 SECONDS
	priority = PROCESS_PRIORITY_LOW
	fires_at_gamestates = list(GAME_STATE_PLAYING)
	processes.abandoned_items = src

/process/abandoned_items/fire()
	if (!abandoned_items)
		return
	var/now = world.time
	for (var/obj/item/I in abandoned_items.pop_due(now, ABANDONED_ITEM_BATCH))
		if (I.check_abandonment(now) || QDELETED(I) || !I.abandonment_index)
			continue
		var/due = I.abandonment_next_check(now)
		abandoned_items.schedule(I, due > now ? due : 0)

/process/abandoned_items/reset_current_list()
	return // Never copy or retain a second candidate list.
