// A deadline queue files items by the world.time they fall due, in buckets of
// `bucket` deciseconds, so a pass touches only the buckets that are due and
// never the items still waiting. It replaces sweeping a whole registry with a
// cursor to ask every item whether its time has come.
//
// An item is popped once its whole bucket lies in the past, so it is never
// early and at most one bucket late. Popping removes it from the queue; the
// owner files it again (schedule()) if it should wake once more. Items are
// any datum or atom; the queue holds them, so their Destroy() must cancel().
// Runtime only: owners file their items again after a load.

/datum/deadline_queue
	var/bucket = 10
	var/list/buckets = null // "[index]" -> list(item = TRUE)
	var/list/where = null // item -> bucket index
	var/next_index = null // smallest index that may hold items
	var/count = 0

/datum/deadline_queue/New(bucket_size = 10)
	bucket = max(1, bucket_size)
	buckets = list()
	where = list()

/datum/deadline_queue/Destroy()
	buckets = null
	where = null
	return ..()

/// Files item to fall due at world.time `when`, replacing any earlier filing.
/datum/deadline_queue/proc/schedule(item, when)
	if (isnull(item))
		return
	cancel(item)
	// Anything already due files into the newest wholly past bucket (-1 in the
	// first bucket of the round), so the next pass takes it and the walk never
	// starts far behind the present.
	var/index = when <= world.time ? round(world.time / bucket) - 1 : round(when / bucket)
	var/key = "[index]"
	var/list/B = buckets[key]
	if (!B)
		B = list()
		buckets[key] = B
	B[item] = TRUE
	where[item] = index
	count++
	if (isnull(next_index) || index < next_index)
		next_index = index

/// Takes item out of the queue. Returns TRUE when it was filed.
/datum/deadline_queue/proc/cancel(item)
	if (isnull(item) || !count)
		return FALSE
	var/index = where[item]
	if (isnull(index))
		return FALSE
	where -= item
	var/key = "[index]"
	var/list/B = buckets[key]
	if (B)
		B -= item
		if (!B.len)
			buckets -= key
	count--
	if (!count)
		next_index = null
	return TRUE

/// TRUE when item is filed.
/datum/deadline_queue/proc/holds(item)
	return !isnull(item) && count && !isnull(where[item])

/// Takes out and returns up to `limit` items whose bucket is wholly before now.
/// The walk from the oldest filed bucket advances one step per bucket of
/// elapsed time, so a pass with nothing due costs a step or two.
/datum/deadline_queue/proc/pop_due(now = world.time, limit = 256)
	. = list()
	if (!count)
		return
	// The newest bucket whose every moment is at or before now.
	var/last = round((now + 1) / bucket) - 1
	while (count && next_index <= last && length(.) < limit)
		var/key = "[next_index]"
		var/list/B = buckets[key]
		if (!B || !B.len)
			buckets -= key
			next_index++
			continue
		for (var/item in B.Copy())
			. += item
			where -= item
			count--
			B -= item
			if (length(.) >= limit)
				break
		if (!B.len)
			buckets -= key
			next_index++
	if (!count)
		next_index = null

/// Every filed item, for a rare pass over all of them (a season change).
/datum/deadline_queue/proc/items()
	. = list()
	for (var/item in where)
		. += item
