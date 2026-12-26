// Launcher Discord presence: which region and map a launcher's player is on.
// The keys, topic handling, and peer presence resolution are the shared core's
// (core/core/modules/host/launcher_presence.dm); this subtype supplies Civ13's
// shard_group region name, active map title, and peer status lookup.

/datum/launcher_presence/civ13

/datum/launcher_presence/civ13/display_region()
	return shard_group && shard_group.enabled ? shard_group.name : null

/datum/launcher_presence/civ13/display_map()
	return map ? map.title : null

/datum/launcher_presence/civ13/peer_where(poll_id)
	if (!shard_group || !shard_group.enabled)
		return null
	return resolve_peer_where(poll_id, shard_group.region, shard_group.peers)
