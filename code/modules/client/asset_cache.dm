/*
Asset cache quick users guide:

Make a datum at the bottom of this file with your assets for your thing.
The simple subsystem will most like be of use for most cases.
Then call get_asset_datum() with the type of the datum you created and store the return
Then call .send(client) on that stored return value.

You can set verify to TRUE if you want send() to sleep until the client has the assets.
*/


// Amount of time(ds) MAX to send per asset, if this get exceeded we cancel the sleeping.
// This is doubled for the first asset, then added per asset after
#define ASSET_CACHE_SEND_TIMEOUT 7

//When sending multiple assets, how many before we give the client a quaint little sending resources message
#define ASSET_CACHE_TELL_CLIENT_AMOUNT 8

//When passively preloading assets, how many to send at once? Too high creates noticeable lag where as too low can flood the client's cache with "verify" files
#define ASSET_CACHE_PRELOAD_CONCURRENT 3

/client
	var/list/cache = list() // List of all assets sent to this client by the asset cache.
	var/list/completed_asset_jobs = list() // List of all completed jobs, awaiting acknowledgement.
	var/list/sending = list()
	var/last_asset_job = FALSE // Last job done.

//This proc sends the asset to the client, but only if it needs it.
//This proc blocks(sleeps) unless verify is set to false
/// Sends the named cached asset to client, once, optionally verifying the transfer. Returns TRUE if it sent.
/proc/send_asset(var/client/client, var/asset_name, var/verify = TRUE)
	if(!istype(client))
		if(ismob(client))
			var/mob/M = client
			if(M.client)
				client = M.client

			else
				return FALSE

		else
			return FALSE

	if(client.cache.Find(asset_name) || client.sending.Find(asset_name))
		return FALSE

	client << browse_rsc(asset_cache.cache[asset_name], asset_name)
	if(!verify || !winexists(client, "asset_cache_browser")) // Can't access the asset cache browser, rip.
		if(client)
			client.cache += asset_name
		return TRUE
	if(!client)
		return FALSE

	client.sending |= asset_name
	var/job = ++client.last_asset_job

	show_browse(client, {"
	<script>
		window.location.href="?asset_cache_confirm_arrival=[job]"
	</script>
	"}, "window=asset_cache_browser")

	var/t = FALSE
	var/timeout_time = (ASSET_CACHE_SEND_TIMEOUT * client.sending.len) + ASSET_CACHE_SEND_TIMEOUT
	while (client && !client.completed_asset_jobs.Find(job) && t < timeout_time) // Reception is handled in Topic()
		sleep(1) // Lock up the caller until this is received.
		t++

	if (client)
		client.sending -= asset_name
		client.cache |= asset_name
		client.completed_asset_jobs -= job

	return TRUE

//This proc blocks(sleeps) unless verify is set to false
/// Sends every asset named in asset_list to client, skipping ones already sent.
/proc/send_asset_list(var/client/client, var/list/asset_list, var/verify = TRUE)
	if (!istype(client))
		if (ismob(client))
			var/mob/M = client
			if (M.client)
				client = M.client
			else
				return FALSE
		else
			return FALSE

	var/list/unreceived = asset_list - (client.cache + client.sending)
	if (!unreceived || !unreceived.len)
		return FALSE
	if (unreceived.len >= ASSET_CACHE_TELL_CLIENT_AMOUNT)
		to_chat(client, "Sending Resources...")
	for (var/asset in unreceived)
		if (asset in asset_cache.cache)
			client << browse_rsc(asset_cache.cache[asset], asset)

	if (!verify || !winexists(client, "asset_cache_browser")) // Can't access the asset cache browser, rip.
		if (client)
			client.cache += unreceived
		return TRUE
	if (!client)
		return FALSE
	client.sending |= unreceived
	var/job = ++client.last_asset_job

	show_browse(client, {"
	<script>
		window.location.href="?asset_cache_confirm_arrival=[job]"
	</script>
	"}, "window=asset_cache_browser")

	var/t = FALSE
	var/timeout_time = ASSET_CACHE_SEND_TIMEOUT * client.sending.len
	while (client && !client.completed_asset_jobs.Find(job) && t < timeout_time) // Reception is handled in Topic()
		sleep(1) // Lock up the caller until this is received.
		t++

	if (client)
		client.sending -= unreceived
		client.cache |= unreceived
		client.completed_asset_jobs -= job

	return TRUE

//This proc will download the files without clogging up the browse() queue, used for passively sending files on connection start.
//The proc calls procs that sleep for long times.
/// Sends files to client one at a time, optionally registering each as an asset.
/proc/getFilesSlow(var/client/client, var/list/files, var/register_asset = TRUE)
	var/concurrent_tracker = 1
	for (var/file in files)
		if (!client)
			break
		if (register_asset)
			register_asset(file,files[file])
		if(concurrent_tracker >= ASSET_CACHE_PRELOAD_CONCURRENT)
			concurrent_tracker = 1
			send_asset(client, file)
		else
			concurrent_tracker++
			send_asset(client, file, verify = FALSE)
		sleep(0) //queuing calls like this too quickly can cause issues in some client versions

//This proc "registers" an asset, it adds it to the cache for further use, you cannot touch it from this point on or you'll fuck things up.
//if it's an icon or something be careful, you'll have to copy it before further use.
/// Adds asset to the asset cache under asset_name.
/proc/register_asset(var/asset_name, var/asset)
	asset_cache.cache[asset_name] = asset

//These datums are used to populate the asset cache, the proc "register()" does this.

//all of our asset datums, used for referring to these later
/var/global/list/asset_datums = list()

//get a assetdatum or make a new one
/// Returns the asset datum of the given type, creating and registering it on first use.
/proc/get_asset_datum(var/type)
	if (!(type in asset_datums))
		var/datum/asset/A = new type()
		// Restored rounds skip roundstart; first use still needs its resources.
		A.register()
		return A
	return asset_datums[type]

/datum/asset/New()
	asset_datums[type] = src

/// Registers this asset's files in the cache. Overridden by subtypes.
/datum/asset/proc/register()
	return

/// Sends this asset's files to client. Overridden by subtypes.
/datum/asset/proc/send(client)
	return

//If you don't need anything complicated.
/datum/asset/simple
	var/assets = list()
	var/verify = FALSE

/datum/asset/simple/register()
	for (var/asset_name in assets)
		register_asset(asset_name, assets[asset_name])
/datum/asset/simple/send(client)
	send_asset_list(client,assets,verify)


//DEFINITIONS FOR ASSET DATUMS START HERE.

/datum/asset/nanoui
	var/list/common = list()

	var/list/common_dirs = list(
		"UI/css/",
		"UI/images/",
		"UI/images/status_icons/",
		"UI/js/",
		"UI/fonts/"
	)
	var/list/uncommon_dirs = list()

/datum/asset/nanoui/register()
	// Crawl the directories to find files.
#ifdef CORE_HAS_ASSETS
	if (civ13_nanoui_webroot_active(null))
		return
#endif
	for (var/path in common_dirs)
		var/list/filenames = flist(path)
		for (var/filename in filenames)
			if (copytext(filename, length(filename)) != "/") // Ignore directories.
				if (fexists(path + filename))
					common[filename] = fcopy_rsc(path + filename)
					register_asset(filename, common[filename])
	for (var/path in uncommon_dirs)
		var/list/filenames = flist(path)
		for (var/filename in filenames)
			if (copytext(filename, length(filename)) != "/") // Ignore directories.
				if (fexists(path + filename))
					register_asset(filename, fcopy_rsc(path + filename))

/datum/asset/nanoui/send(client, uncommon)
	if (!islist(uncommon))
		uncommon = list(uncommon)

	send_asset_list(client, uncommon, FALSE)
#ifdef CORE_HAS_ASSETS
	if (civ13_nanoui_webroot_active(client))
		return
#endif
	send_asset_list(client, common, TRUE)

/*
	Asset cache
*/
var/decl/asset_cache/asset_cache = new()

/decl/asset_cache
	var/list/cache

/decl/asset_cache/New()
	..()
	cache = new


/// Roundstart hook: registers all asset datums and sends them to connected clients.
/hook/roundstart/proc/send_assets()
	for (var/type in typesof(/datum/asset) - list(/datum/asset, /datum/asset/simple))
		var/datum/asset/A = new type()
		A.register()

	for (var/client/C in clients)
#ifdef CORE_HAS_ASSETS
		if (civ13_nanoui_webroot_active(C))
			continue
#endif
		// Doing this to a client too soon after they've connected can cause issues, also the proc we call sleeps.
		spawn(10)
			getFilesSlow(C, asset_cache.cache, FALSE)

	return TRUE

// Modern resources are sent only when opening an adapted UI.
/datum/asset/simple/civ13_tgui
	var/list/sources = list(
		"civ13-tgui-bootstrap.js" = 'UI/tgui/civ13-tgui-bootstrap.js',
		"civ13-tgui.js" = 'UI/tgui/civ13-tgui.js',
		"civ13-tgui.css" = 'UI/tgui/civ13-tgui.css'
	)

// Short digest of the three modern screen files, set when they are registered.
var/global/civ13_tgui_assets_version = ""

// The page loads the files under names that carry their digest. A client that
// reconnects to an updated world keeps its browser's memory of the old files
// by name, so plain names gave it the old bundle against new data: a blank
// window until the game was restarted.
/// Returns an asset file name with version inserted before the extension, or name unchanged without a version.
/proc/civ13_tgui_versioned_name(name, version)
	if (!version)
		return name
	var/dot = findlasttext(name, ".")
	return dot ? "[copytext(name, 1, dot)].[version][copytext(name, dot)]" : "[name].[version]"

/// Returns the current version tag of the TGUI assets, registering them if needed.
/proc/civ13_tgui_version()
	get_asset_datum(/datum/asset/simple/civ13_tgui)
	return civ13_tgui_assets_version

/datum/asset/simple/civ13_tgui/register()
	var/digests = ""
	for (var/name in sources)
		register_asset(name, sources[name])
		digests += "[md5(sources[name])]"
	civ13_tgui_assets_version = copytext(md5(digests), 1, 13)
	// Only the versioned copies are sent; the plain names stay registered.
	assets = list()
	for (var/name in sources)
		assets[civ13_tgui_versioned_name(name, civ13_tgui_assets_version)] = sources[name]
	..()
