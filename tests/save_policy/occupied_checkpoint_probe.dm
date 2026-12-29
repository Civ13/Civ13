// Stubs and checks for occupied_checkpoint.dm; run_occupied_checkpoint_probe.py adds the real file.
#define SECONDS *10
#define MINUTES SECONDS*60
#define PERSISTENCE_AUTOSAVE_INTERVAL (20 MINUTES)
#define GAME_STATE_PLAYING 3

/world
	fps = 100

var/list/persistence_last_save = list("generation" = "loaded")
var/nextsave = 0
var/persistence_reboot_scheduled = FALSE
var/saving = FALSE
var/list/staff_lines = list()

/datum/config_stub/var/skip_persistence_saving = FALSE
var/datum/config_stub/config = new
/datum/map_stub
	var/persistence = TRUE
	var/own = 0
	proc/world_save_interval()
		return own
var/datum/map_stub/map = new
/datum/restart_stub
	var/startup_hold = FALSE
	var/busy = FALSE
var/datum/restart_stub/persistence_restart = new
/datum/storage_stub/var/last_error = "a picture"
var/datum/storage_stub/map_storage = new
/datum/group_stub
	var/enabled = TRUE
	var/name = "Gaia"
var/datum/group_stub/shard_group = new
/datum/ticker_stub
	var/current_state = GAME_STATE_PLAYING
	var/works = TRUE
	var/saves = 0
	var/lastTickerTime
	proc/savemap()
		saves++
		if(works) persistence_last_save = list("generation" = "save [saves]")
		return works
var/datum/ticker_stub/ticker = new
/datum/track_stub/var/first_run
/datum/processes_stub
	var/datum/track_stub/time_track
	var/datum/ticker_stub/ticker
var/datum/processes_stub/processes

/proc/to_chat()
/proc/message_admins()
/proc/log_game()
/proc/log_world()
/proc/persistence_last_save_refresh()
/proc/persistence_wait_for_safe_vehicle_state()
/proc/persistence_admission_blocked()
	return FALSE
/proc/persistence_save_active()
	return saving
/proc/persistence_idle_save_interval()
	return map.own || PERSISTENCE_AUTOSAVE_INTERVAL
/proc/discord_asay_log(name, text, place)
	staff_lines += "[place]: [text]"

/proc/expect(what, got, wanted)
	text2file("[got == wanted ? "ok" : "FAIL"] [what]: [got], wanted [wanted]", "result.txt")

// Moves the start of the count back, as if that much time had been played.
/proc/play(time)
	persistence_checkpoint_age()
	persistence_checkpoint_baseline["timeofday"] -= time
	persistence_checkpoint_retry_at -= time

// Runs one look of the loop and waits out the warning and the save.
/proc/look()
	. = persistence_occupied_checkpoint()
	while(persistence_checkpoint_running) sleep(1)

/world/New()
	spawn(1)
		run_checks()

/proc/run_checks()
	// Ports ten apart start together, neighbours do not; every region has begun by 20 minutes.
	expect("latest start", persistence_checkpoint_due(1710) + 900, 12000)
	expect("neighbour starts sooner", persistence_checkpoint_due(1719), persistence_checkpoint_due(1710) - 900)
	var/due = persistence_checkpoint_due()
	// A world just loaded counts from its first look, however old its save is.
	expect("fresh world waits", look(), FALSE)
	play(due - 100)
	expect("not due yet", look(), FALSE)
	// A freeze by the host is no play.
	var/frozen = 8 * 36000
	persistence_checkpoint_baseline["timeofday"] -= frozen
	wall_clock_frozen_total += frozen
	expect("frozen time does not count", look(), FALSE)
	play(200)
	expect("due", look(), TRUE)
	expect("saved once", ticker.saves, 1)
	expect("counts anew after a save", look(), FALSE)
	// Any other completed save counts too.
	play(due)
	persistence_last_save = list("generation" = "by hand")
	expect("a save by hand moves it", look(), FALSE)
	// Held while another save runs.
	play(due)
	saving = TRUE
	expect("held", look(), FALSE)
	saving = FALSE
	// A failure waits ten minutes, keeps the age, and tells staff once in six.
	ticker.works = FALSE
	expect("tries", look(), TRUE)
	expect("staff told", staff_lines.len, 1)
	expect("staff line", !!findtext(staff_lines[1], "Gaia: The automatic save failed (1 in a row)"), TRUE)
	expect("backs off", look(), FALSE)
	for(var/i in 1 to 5)
		persistence_checkpoint_retry_at = 0
		look()
	expect("staff not told each time", staff_lines.len, 1)
	persistence_checkpoint_retry_at = 0
	ticker.works = TRUE
	expect("tries again", look(), TRUE)
	expect("saved at last", persistence_checkpoint_failures, 0)
	// The persistent station keeps its own hour.
	map.own = 36000
	play(12000)
	expect("own interval", look(), FALSE)
	play(24000)
	expect("own interval due", look(), TRUE)
	text2file("DONE", "result.txt")
	world.Del()
