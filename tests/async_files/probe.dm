// Native fixture: a disk that does not answer must not stop the world. A named
// pipe nobody writes to stands in for that disk. The production files are
// included unchanged (run.py stages them).
#define TRUE 1
#define FALSE 0

var/list/checks = list()
var/list/failed = list()
var/ticks = 0

/proc/check(label, ok)
	checks += label
	if (!ok)
		failed += label

/proc/count_ticks()
	set waitfor = FALSE
	while (TRUE)
		sleep(world.tick_lag)
		ticks++

/proc/lets_go(pipe)
	set waitfor = FALSE
	sleep(5)
	shell("(exec 3<>[pipe]; sleep 0.3) &")

// What save_stream.dm expects of the game.
/datum/proc/Destroy(force = FALSE)
	return

/datum/save_stream/slow/may_wait()
	return helper_can_wait()

/datum/save_stream/slow/impatient
	var/patience = 5
/datum/save_stream/slow/impatient/disk_wait()
	if (--patience < 0)
		throw EXCEPTION("stopped by the stall watchdog")

/datum/patience
	var/left = 5
/datum/patience/proc/waiting()
	if (--left < 0)
		throw EXCEPTION("stopped by the stall watchdog")

/world/New()
	..()
	count_ticks()
	spawn(1)
		run_checks()
		text2file(json_encode(list("checks" = length(checks), "failed_labels" = failed, "ticks" = ticks)), "result.json")
		shutdown()

/proc/run_checks()
	var/linked = async_files_ready()
	check("library found when it is there", linked == !!fexists("libsavestream.so"))

	// Reading.
	text2file("one", "list.txt")
	check("text read", async_file_text("list.txt") == file2text("list.txt"))
	check("missing file", isnull(async_file_text("none.txt")))

	// Copying.
	var/copied = async_file_copy("list.txt", "folder/list.txt")
	if (!linked)
		check("no copy without the library", isnull(copied) && !fexists("folder/list.txt"))
		var/datum/async_file_watch/idle = new("list.txt")
		check("no look without the library", !idle.look() && !idle.looking() && !idle.changed())
		return
	check("copied", copied == TRUE && file2text("folder/list.txt") == file2text("list.txt"))
	check("failed copy", async_file_copy("none.txt", "folder/none.txt") == FALSE)

	// Watching one file.
	var/datum/async_file_watch/watch = new("list.txt")
	check("first look", look_now(watch) && watch.changed() && findtext(watch.text, "one") && !watch.changed())
	check("unchanged file", look_now(watch) && !watch.changed() && findtext(watch.text, "one"))
	fdel("list.txt")
	check("file gone", look_now(watch) && watch.changed() && isnull(watch.text))
	check("still gone", look_now(watch) && !watch.changed())
	text2file("two", "list.txt")
	check("file back", look_now(watch) && watch.changed() && findtext(watch.text, "two"))

	// A disk that does not answer.
	var/before = ticks
	shell("mkfifo read.pipe copy.pipe stuck.pipe")
	lets_go("read.pipe")
	async_file_text("read.pipe")
	check("world ran during a slow read", ticks - before >= 4)
	before = ticks
	lets_go("copy.pipe")
	check("slow copy finished", async_file_copy("copy.pipe", "copied") == TRUE)
	check("world ran during a slow copy", ticks - before >= 4)
	var/gave_up = FALSE
	try
		async_file_copy("stuck.pipe", "copied", new /datum/patience, "waiting")
	catch
		gave_up = TRUE
	check("a copy can be given up", gave_up)

	// A save stream whose helper is slow, then one whose helper never answers.
	var/datum/save_stream/slow/stream = new(null, "slow_helper.py")
	check("slow stream opened", stream.open_write("level.delay-0.5"))
	before = ticks
	stream.put("/a", 1)
	check("first batch", stream.flush())
	stream.put("/a", 2)
	check("second batch", stream.flush())
	check("world ran between batches", ticks - before >= 4)
	before = ticks
	var/list/summary = stream.finish()
	check("slow stream published", islist(summary) && summary["published"])
	check("world ran during the finish", ticks - before >= 8)
	var/datum/save_stream/slow/impatient/stuck = new(null, "slow_helper.py")
	check("stuck stream opened", stuck.open_write("level.delay-stuck"))
	stuck.put("/a", 1)
	stuck.flush()
	stuck.put("/a", 2)
	gave_up = FALSE
	try
		stuck.flush()
	catch
		gave_up = TRUE
	stuck.abort()
	check("a stuck stream can be given up", gave_up && isnull(stuck.id))
	stuck.put_after_close()

/datum/save_stream/slow/impatient/proc/put_after_close()
	mode = "write"
	batch += "N"
	check("nothing is sent to a closed session", !flush())

/proc/look_now(datum/async_file_watch/watch)
	if (!watch.look())
		return FALSE
	while (watch.looking())
		sleep(world.tick_lag)
	return TRUE
