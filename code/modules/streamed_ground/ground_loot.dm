// Loot on streamed ground (streamed_ground.dm). The ground source stocks
// containers as it makes them. One that has been opened fills again when
// nobody has opened it for the map's streamed_loot_days: as its ground loads,
// or as it is opened, whichever comes first. Nothing keeps a list of them.
//
// It does not fill again inside a safehouse, off the tile it was stocked on,
// with a lock on it, or while it still holds more than GROUND_LOOT_LEFT things.
// One that was destroyed is gone.

/obj/map_metadata
	/// Game days (two real hours each) a looted container stays unopened before it fills again. 0 for never.
	var/streamed_loot_days = 30

/obj
	/// list(x, y) (or legacy "x,y") of the tile the ground source stocked it on. Null for everything else.
	var/ground_stock = null
	/// TRUE while stock_first() deferred creating items until someone opens, examines or breaks it.
	var/ground_unstocked = FALSE
	/// Game day it was last opened, or null while it holds just what it was stocked with.
	var/ground_opened = null

/// Returns the number of the minute on the real clock.
/proc/ground_minute()
	var/list/now = world_calendar_now()
	return now[1] * 1440 + round(now[2] / 600)

/// Returns the number of the game day, counted on the real clock so that it goes on while the server is down.
/proc/ground_day()
	return round(ground_minute() / GROUND_DAY_MINUTES)

/// Returns the game day the container recorded as thing was last opened, or null.
/proc/ground_opened_in(list/thing)
	return thing["v"]?["ground_opened"] || text2num(thing["n"]?["ground_opened"])

/// Puts loot into O, a container this source placed. What it puts there may be random. Must not sleep.
/datum/ground_source/proc/stock(obj/O)
	return

/// Returns TRUE when O still stands on the tile ground_stock recorded (supports numeric list(x, y) and legacy "x,y" saves).
/proc/ground_stock_matches(obj/O)
	if (!O || !isturf(O.loc))
		return FALSE
	var/wx = streamed_ground ? streamed_ground.world_x(O) : O.x
	var/wy = streamed_ground ? streamed_ground.world_y(O) : O.y
	var/gs = O.ground_stock
	if (islist(gs))
		var/list/L = gs
		return L.len == 2 && L[1] == wx && L[2] == wy
	return istext(gs) && gs == "[wx],[wy]"

/// Marks O, which furnish() has just placed, to stock lazily on first interaction and refill later.
/datum/ground_source/proc/stock_first(obj/O)
	var/wx = streamed_ground ? streamed_ground.world_x(O) : O.x
	var/wy = streamed_ground ? streamed_ground.world_y(O) : O.y
	O.ground_stock = list(wx, wy)
	O.ground_unstocked = TRUE

/// Stocks this container on first interaction when streamed ground deferred its contents.
/obj/proc/ground_ensure_stocked()
	if (!ground_unstocked)
		return FALSE
	ground_unstocked = FALSE
	ground_mark_turf_dirty(src)
	if (!streamed_ground || !streamed_ground.source || !ground_stock_matches(src))
		return FALSE
	var/wx = streamed_ground.world_x(src)
	var/wy = streamed_ground.world_y(src)
	var/rng = rand(1, 16777215)
	rand_seed(ground_hash(streamed_ground.seed, wx, wy, 173 + storey_fitting * 8))
	try
		streamed_ground.source.stock(src)
	catch (var/exception/E)
		rand_seed(rng)
		throw E
	rand_seed(rng)
	return TRUE

/// Called as someone opens it.
/obj/proc/ground_open()
	ground_mark_turf_dirty(src)
	ground_ensure_stocked()
	streamed_ground?.refill(src)
	if (isnull(ground_opened))
		outbreak()?.dead.shut_in(src)
	ground_opened = ground_day()
	tutorial_event_for(usr, "dead_house") // outbreak/lessons.dm

/// Fills O again when it is due. Returns TRUE when it did.
/datum/streamed_ground/proc/refill(obj/O)
	if (!O.ground_stock || isnull(O.ground_opened) || !map.streamed_loot_days || ground_day() - O.ground_opened < map.streamed_loot_days)
		return FALSE
	if (!ground_stock_matches(O) || home_at(world_x(O), world_y(O)) || host_lock(O))
		return FALSE
	var/obj/structure/closet/C = istype(O, /obj/structure/closet) ? O : null
	if (C?.custom_code)
		return FALSE
	var/left = 0
	for (var/obj/item/I in O.contents)
		left++
	if (left > GROUND_LOOT_LEFT)
		return FALSE
	if (C?.opened)
		// Shut by hand: close() would sweep up what lies around it.
		C.opened = FALSE
		C.icon_state = C.icon_closed
		C.density = initial(C.density)
		C.update_icon()
	O.ground_unstocked = FALSE
	source.stock(O)
	O.ground_opened = null
	refills++
	return TRUE

// Taking something out counts as opening: a lid can stand open for days.
/obj/structure/closet/Exited(atom/movable/gone)
	..()
	if (ground_stock)
		ground_mark_turf_dirty(src)
		ground_opened = ground_day()

/obj/item/weapon/storage/Exited(atom/movable/gone)
	..()
	if (ground_stock)
		ground_mark_turf_dirty(src)
		ground_opened = ground_day()
