// Reading and copying files without stopping the world.
//
// file2text(), fcopy() and savefiles run on the world's only thread: while the
// disk is busy nobody can move, talk or stay connected. On 2026-12-21 one read
// of three small files held the gateway for 37 seconds. Files that are looked
// at again and again, or are large, go through here instead: a thread in the
// stream save library (tools/savestream, savestream_file_*) does the work and
// the world asks for the result.
//
// Without that library (it needs call_ext, so a trusted daemon) async_files_ready()
// is FALSE and callers use the ordinary procs.
//
//   var/text = async_file_text(path)     // sleeps until read; null when missing or unreadable
//   async_file_copy(source, target)      // sleeps until copied; TRUE, FALSE, or null when unavailable
//   var/datum/async_file_watch/W = new(path)   // for a poller that must not sleep
//   W.look(); ... if (W.changed()) use(W.text)

// null until the library has been looked for.
var/global/async_files_state = null

/// Calls one function of the stream save library. Returns its text, or null when the call failed.
/proc/async_file_call(function, list/arguments)
	try
		return call_ext(world.system_type == MS_WINDOWS ? "savestream.dll" : "./libsavestream.so", function)(arglist(arguments))
	catch
		return null

/// Returns TRUE when files can be read and copied in the background.
/proc/async_files_ready()
	if (isnull(async_files_state))
		async_files_state = FALSE
		if (fexists(world.system_type == MS_WINDOWS ? "savestream.dll" : "libsavestream.so"))
			// An older library answers without "files=".
			if (findtext(async_file_call("savestream_version", list()), "files=1"))
				async_file_call("savestream_file_reset", list()) // jobs from before a reboot
				async_files_state = TRUE
	return async_files_state

/// Returns the finished result of a background file job, or null while it is still running.
/proc/async_file_result(job)
	var/result = async_file_call("savestream_file_result", list(job))
	if (result == "WAIT")
		return null
	return istext(result) ? result : "ERR:no answer"

/// Reads a text file, sleeping until the disk has answered. Returns null when it is missing or unreadable.
/proc/async_file_text(path)
	if (async_files_ready())
		var/datum/async_file_watch/watch = new(path)
		if (watch.look())
			while (watch.looking())
				sleep(world.tick_lag)
			return watch.text
	try
		return fexists(path) ? file2text(path) : null
	catch
		return null

/// Copies a file, sleeping until it is done. Returns TRUE or FALSE, or null when nothing was started.
/// The proc named waiting is called on waiter before every sleep, and may throw to give up.
/proc/async_file_copy(source, target, datum/waiter = null, waiting = null)
	if (!async_files_ready())
		return null
	var/job = async_file_call("savestream_file_copy", list("[source]", "[target]"))
	if (!istext(job) || findtext(job, "ERR:") == 1)
		return null
	var/result = async_file_result(job)
	while (isnull(result))
		if (waiter)
			call(waiter, waiting)()
		sleep(world.tick_lag)
		result = async_file_result(job)
	if (result != "OK")
		world.log << "Background copy of [source] to [target] failed: [result]"
		return FALSE
	return TRUE

// One file that is looked at repeatedly. A look that finds the file unchanged
// (same time, size and identity on disk) does not read it again.
/datum/async_file_watch
	var/path
	var/text = null // the last text read; null when missing or never read
	var/stamp = "" // what the file looked like when it was read
	var/job = null // the look in progress
	var/fresh = FALSE // text changed since changed() last said so

/datum/async_file_watch/New(new_path)
	..()
	path = new_path

/// Starts looking at the file, unless a look is already under way. Returns FALSE when it cannot be started.
/datum/async_file_watch/proc/look()
	if (job)
		return TRUE
	if (!async_files_ready())
		return FALSE
	var/started = async_file_call("savestream_file_read", list(path, stamp))
	if (!istext(started) || findtext(started, "ERR:") == 1)
		return FALSE
	job = started
	return TRUE

/// Returns TRUE while a look is under way, taking its result when it is done.
/datum/async_file_watch/proc/looking()
	if (!job)
		return FALSE
	var/result = async_file_result(job)
	if (isnull(result))
		return TRUE
	job = null
	if (copytext(result, 1, 5) == "DATA")
		var/line = findtext(result, "\n")
		stamp = copytext(result, 5, line)
		text = copytext(result, line + 1)
		fresh = TRUE
	else if (result != "SAME")
		// Missing or unreadable: read it whole at the next look.
		stamp = ""
		fresh = !isnull(text)
		text = null
	return FALSE

/// Returns TRUE once for every change the finished looks have found.
/datum/async_file_watch/proc/changed()
	if (looking() || !fresh)
		return FALSE
	fresh = FALSE
	return TRUE
