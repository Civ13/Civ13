// Files that belong to a player's account rather than to one land: ship
// sketches, the sticker album, nomad reputation, a god's name, rites and
// customs, bed loss notices (preferences use shared_prefs_path). In a shard
// group every region keeps them in one folder beside the region folders,
// <group root>/shared-accounts/, so they follow the player from region to
// region. A lone server keeps them in its own data/ and SQL/ folders.
//
// Before a shared file exists it is seeded from the region copies: the
// mainland's first (every character starts there), then this region's, then
// the other lands'; never the gateway's, which only passes players on.

/proc/account_files_shared()
	return shard_group && shard_group.enabled && region_id_valid(shard_group.region)

/proc/account_file_account_valid(account)
	return istext(account) && length(account) && length(account) <= 64 && account == ckey(account)

// <root>/shared-accounts/<store>/<k>/<account>.<ext> in a shard group, else null.
/proc/account_shared_path(store, account, ext)
	if (!account_files_shared() || !account_file_account_valid(account))
		return null
	return "../shared-accounts/[store]/[copytext(account, 1, 2)]/[account].[ext]"

// The same path in the other regions' folders, in seeding order.
/proc/account_region_copies(relative)
	var/list/paths = list()
	if (!account_files_shared())
		return paths
	if (region_id_valid(shard_group.mainland) && shard_group.mainland != shard_group.region)
		paths += "../[shard_group.mainland]/[relative]"
	if (shard_group.kind != "GATEWAY")
		paths += relative
	for (var/id in shard_group.order)
		var/list/peer = shard_group.peers[id]
		if (id == shard_group.mainland || !region_id_valid(id) || !islist(peer) || peer["kind"] == "GATEWAY")
			continue
		paths += "../[id]/[relative]"
	return paths

// A whole shared file (not per account): its shared path, seeded from the
// first region copy that exists. A lone server uses relative as it is.
/proc/account_shared_whole_file(name, relative)
	if (!account_files_shared())
		return relative
	var/path = "../shared-accounts/[name]"
	if (!fexists(path))
		for (var/source in account_region_copies(relative))
			if (fexists(source))
				fcopy(source, path)
				break
	return path

// Replaces a file without ever leaving it missing, so another region reading
// it mid-write never falls back to an older regional copy.
/proc/account_file_write(path, text)
	if (!istext(path) || !istext(text))
		return FALSE
	if (fexists(path) && file2text(path) == text)
		return TRUE
	var/temp = "[path].[world.port]-[world.time].tmp"
	fdel(temp)
	text2file(text, temp)
	if (!fexists(temp))
		return FALSE
	. = fcopy(temp, path)
	fdel(temp)

// A returning player's account files may have changed in another region:
// drop what this world cached for them so it is read again.
/proc/account_files_arrived(account)
	if (!account_files_shared() || !account_file_account_valid(account))
		return
	design_sketchbook_arrived(account)
	if (islist(GLOB.sticker_collections))
		GLOB.sticker_collections -= account
	nomad_rep_arrived(account)

// Whether a whole shared file (account_shared_whole_file) should be read again:
// another region may have written it. Looks at most every 5 seconds, or now
// when fresh is set (before a change, so it lands on the latest copy).
/proc/account_whole_file_stale(path, fresh = FALSE)
	var/static/list/texts = null
	var/static/list/next_look = null
	if (!account_files_shared())
		return FALSE
	if (!texts)
		texts = list()
		next_look = list()
	if (!fresh && world.time < (next_look[path] || 0))
		return FALSE
	next_look[path] = world.time + 5 SECONDS
	var/text = fexists(path) ? file2text(path) : ""
	if (text == texts[path])
		return FALSE
	texts[path] = text
	return TRUE

// Writes a whole shared file (or the lone server's own copy).
/proc/account_whole_file_save(path, text)
	if (!account_files_shared())
		if (fexists(path))
			fdel(path)
		return text2file(text, path)
	. = account_file_write(path, text)
	account_whole_file_stale(path, TRUE) // remember what was written
