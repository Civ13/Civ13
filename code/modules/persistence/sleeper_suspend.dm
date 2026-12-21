// Regions kept suspended for their sleepers (Val, 2026-12-03): a region with
// players asleep in it who were in the game within the last week stays
// suspended in memory instead of shutting down to disk, so it wakes in seconds
// when they come back. The world only reports how long ago its most recently
// online sleeper was last here (lifecycle status "sleeper_seen_seconds");
// scripts/gaia-host decides what to keep suspended (sleeper_suspend_days).

// world.realtime when a player last had this body: set when they log in and
// when they log off. Saved with the body.
/mob/living/human/var/last_played_realtime = 0

/mob/living/human/proc/note_played_now()
	last_played_realtime = world.realtime

/// TRUE for a living body its player put to sleep and then left, also while it is up working (faction_away_work.dm).
/mob/living/human/proc/sleeper_waiting_offline()
	return (inducedSSD || away_up) && !client && stat != DEAD && !gc_destroyed && !gcDestroyed

/// Seconds since the most recently online sleeper in this world was last in the game,
/// or null when nobody sleeps here (or no sleeper has a known time).
/proc/sleeper_seen_seconds()
	var/newest = null
	var/list/unstamped = null
	for (var/mob/living/human/H in human_mob_list)
		if (!H.sleeper_waiting_offline())
			continue
		if (H.last_played_realtime > 0)
			var/ago = max(0, round((world.realtime - H.last_played_realtime) / 10))
			if (isnull(newest) || ago < newest)
				newest = ago
		else if (H.persistence_owner_ckey && shared_records)
			// A body saved before the stamp existed: the account's newest recorded connection.
			var/owner = H.persistence_owner_ckey
			var/owner_ckey = findtext(owner, "d:") == 1 ? shared_records.account_ckey(owner) : owner
			if (owner_ckey)
				if (!unstamped)
					unstamped = list()
				unstamped[owner_ckey] = TRUE
	if (unstamped)
		var/now = text2num(shared_records.now_unix())
		for (var/list/seen in shared_records.connections)
			if (!islist(seen) || !unstamped[seen["ckey"]])
				continue
			var/at = text2num(shared_records.unix_value(seen["at"]))
			if (!at)
				continue
			var/ago = max(0, round(now - at))
			if (isnull(newest) || ago < newest)
				newest = ago
	return newest
