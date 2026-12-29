// Stubs and checks for occupied_checkpoint.dm; run_occupied_checkpoint_probe.py adds the real file.
#define SECONDS *10
#define MINUTES SECONDS*60
#define PERSISTENCE_AUTOSAVE_INTERVAL (20 MINUTES)
#define GAME_STATE_PLAYING 3
#define GLOBAL_PROC "global"
#define GLOBAL_PROC_REF(X) (/proc/##X)
#define CALLBACK new /datum/callback

/world
	fps = 100

var/list/persistence_last_save = list("generation" = "loaded")
var/nextsave = 0
var/persistence_reboot_scheduled = FALSE
var/saving = FALSE
var/list/staff_lines = list()
var/list/chat_lines = list()
var/list/clients = list()
var/discord_player_count = 0
var/vehicle_waits = 0
var/list/scheduled_timers = list()

/mob/new_player
/mob/living

/datum/client_stub
	var/ckey
	var/key
	var/mob/mob

/datum/callback
	var/object
	var/delegate
	var/list/arguments
	New(thing, proc_path, ...)
		object = thing
		delegate = proc_path
		if(args.len > 2)
			arguments = args.Copy(3)
	proc/Invoke()
		if(object == GLOBAL_PROC)
			return call(delegate)(arglist(arguments || list()))
		return call(object, delegate)(arglist(arguments || list()))

/proc/addtimer(datum/callback/callback, wait = 0)
	scheduled_timers += list(list("callback" = callback, "wait" = wait))
	return TRUE

/proc/fire_next_timer()
	if(!scheduled_timers.len) return 0
	var/list/entry = scheduled_timers[1]
	scheduled_timers.Cut(1, 2)
	var/datum/callback/C = entry["callback"]
	C.Invoke()
	while(persistence_checkpoint_running) sleep(1)
	return entry["wait"]

/datum/bridge_stub
	var/list/ship_placement_applied = list()
	var/list/ship_placement_capture = null
var/datum/bridge_stub/transfer_bridge = new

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
/datum/storage_stub
	var/last_error = "a picture"
	var/ship_placement_fault = FALSE
var/datum/storage_stub/map_storage = new
/datum/shard_group
	var/enabled = TRUE
	var/name = "Gaia"
	var/save_minutes = 0
	var/travel_save_seconds = 60
var/datum/shard_group/shard_group = new
/datum/ticker_stub
	var/current_state = GAME_STATE_PLAYING
	var/works = TRUE
	var/hold_save_ack = FALSE
	var/saves = 0
	var/lastTickerTime
	proc/savemap()
		saves++
		if(works)
			persistence_last_save = list("generation" = "save [saves]")
			if(transfer_bridge && islist(transfer_bridge.ship_placement_applied) && transfer_bridge.ship_placement_applied.len)
				var/list/captured_ids = list()
				for(var/effect_id in transfer_bridge.ship_placement_applied)
					captured_ids += effect_id
				if(hold_save_ack)
					transfer_bridge.ship_placement_capture = list("generation" = "save [saves]", "effects" = captured_ids)
				else
					transfer_bridge.ship_placement_capture = null
					transfer_bridge.ship_placement_applied.Cut()
		return works
var/datum/ticker_stub/ticker = new
/datum/track_stub/var/first_run
/datum/processes_stub
	var/datum/track_stub/time_track
	var/datum/ticker_stub/ticker
var/datum/processes_stub/processes

/proc/to_chat(target, message)
	chat_lines += "[message]"
/proc/message_admins()
/proc/log_game()
/proc/log_world()
/proc/persistence_last_save_refresh()
/proc/persistence_wait_for_safe_vehicle_state()
	vehicle_waits++
/proc/persistence_admission_blocked()
	return FALSE
/proc/persistence_save_active()
	return saving
/proc/persistence_idle_save_interval()
	return map.own || PERSISTENCE_AUTOSAVE_INTERVAL
/proc/discord_players()
	return discord_player_count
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
	map.own = 0
	run_ship_landfall_checks()
	text2file("DONE", "result.txt")
	world.Del()

/proc/make_client(ckey_val, mob/M)
	var/datum/client_stub/C = new
	C.ckey = ckey_val
	C.key = ckey_val
	C.mob = M
	return C

/proc/run_ship_landfall_checks()
	var/base_saves = ticker.saves
	scheduled_timers.Cut()
	chat_lines.Cut()
	clients.Cut()
	vehicle_waits = 0
	shard_group.save_minutes = 0
	// Lobby-only mob/new_player crew do not count as in-world active players.
	var/datum/client_stub/lobby_captain = make_client("captain", new /mob/new_player)
	var/datum/client_stub/lobby_mate = make_client("mate", new /mob/new_player)
	clients += lobby_captain
	clients += lobby_mate
	expect("lobby crew excluded from inworld count", persistence_inworld_active_players(), 0)
	expect("no landfall waiting yet", persistence_ship_landfall_waiting(), FALSE)
	// Arrived ship calls shard_group.request_save_soon() even when save_minutes == 0.
	transfer_bridge.ship_placement_applied["ship-1"] = list("helm" = "tiller")
	expect("landfall waiting", persistence_ship_landfall_waiting(), TRUE)
	shard_group.request_save_soon()
	// Simultaneous second ship placement coalesces into the same 1s timer.
	transfer_bridge.ship_placement_applied["ship-2"] = list("helm" = "tiller-2")
	shard_group.request_save_soon()
	expect("coalesced single timer", scheduled_timers.len, 1)
	var/delay = fire_next_timer()
	expect("1s coalesce delay", delay, 10)
	expect("immediate save with lobby crew and save_minutes 0", ticker.saves, base_saves + 1)
	expect("no chat warning when only lobby crew connected", chat_lines.len, 0)
	expect("no vehicle wait when unpopulated", vehicle_waits, 0)
	expect("ship batch cleared on save", persistence_ship_landfall_waiting(), FALSE)
	expect("no redundant 5s recheck timer after save", scheduled_timers.len, 0)
	// An effect already durable in ship_placement_capture awaiting /save HTTP ack does not trigger another savemap(),
	// while an uncaptured second effect still does.
	clients.Cut()
	clients += lobby_captain
	ticker.hold_save_ack = TRUE
	transfer_bridge.ship_placement_applied["ship-inflight"] = list("helm" = "tiller-c")
	shard_group.request_save_soon()
	fire_next_timer()
	expect("in-flight /save ack saved once", ticker.saves, base_saves + 2)
	expect("in-flight /save ack keeps applied until ack", transfer_bridge.ship_placement_applied.len, 1)
	expect("in-flight /save ack not waiting for disk save", persistence_ship_landfall_waiting(), FALSE)
	expect("in-flight /save ack does not re-arm 5s loop", scheduled_timers.len, 0)
	expect("already-captured ship does not arm timer", persistence_request_ship_landfall_save(), FALSE)
	transfer_bridge.ship_placement_applied["ship-uncaptured"] = list("helm" = "tiller-u")
	expect("uncaptured second ship still waits for disk save", persistence_ship_landfall_waiting(), TRUE)
	ticker.hold_save_ack = FALSE
	transfer_bridge.ship_placement_applied.Cut()
	transfer_bridge.ship_placement_capture = null
	// Unpopulated failure backs off 30s and re-arms (failed savemap() incremented ticker.saves once).
	transfer_bridge.ship_placement_applied["ship-fail"] = list("helm" = "tiller")
	ticker.works = FALSE
	shard_group.request_save_soon()
	fire_next_timer()
	expect("unpopulated failure tried once", ticker.saves, base_saves + 3)
	expect("unpopulated failure backs off 30s", scheduled_timers.len == 1 ? scheduled_timers[1]["wait"] : 0, 300)
	ticker.works = TRUE
	persistence_ship_landfall_retry_at = 0
	fire_next_timer()
	expect("unpopulated retry saves", ticker.saves, base_saves + 4)
	// Partial ship build fault blocks both landfall requests and checkpoints.
	transfer_bridge.ship_placement_applied["ship-fault"] = list("helm" = "tiller")
	map_storage.ship_placement_fault = TRUE
	scheduled_timers.Cut()
	expect("fault blocks landfall request", persistence_request_ship_landfall_save(), FALSE)
	expect("fault reported by block reason", !!persistence_checkpoint_block_reason(), TRUE)
	map_storage.ship_placement_fault = FALSE
	transfer_bridge.ship_placement_applied.Cut()
	// Active in-world mob/living player triggers 5s-warning rate-limited occupied landfall save.
	var/datum/client_stub/settler = make_client("settler", new /mob/living)
	clients += settler
	expect("inworld player counted", persistence_inworld_active_players(), 1)
	chat_lines.Cut()
	vehicle_waits = 0
	transfer_bridge.ship_placement_applied["ship-occupied-1"] = list("helm" = "tiller")
	shard_group.request_save_soon()
	expect("occupied 1s timer armed", fire_next_timer(), 10)
	expect("occupied landfall saved", ticker.saves, base_saves + 5)
	expect("occupied 5s landfall notice sent", chat_lines.len == 1 && !!findtext(chat_lines[1], "A ship has made landfall. The world saves in 5 seconds."), TRUE)
	expect("occupied waited for safe vehicle state", vehicle_waits, 1)
	// A second ship arriving right away is rate-limited by the 2-minute occupied cooldown.
	chat_lines.Cut()
	transfer_bridge.ship_placement_applied["ship-occupied-2"] = list("helm" = "tiller-2")
	shard_group.request_save_soon()
	fire_next_timer()
	expect("rate-limited second occupied arrival did not save immediately", ticker.saves, base_saves + 5)
	expect("rate-limited rearmed for cooldown", scheduled_timers.len == 1 && scheduled_timers[1]["wait"] > 100, TRUE)
	persistence_ship_landfall_last_occupied = world.time - 1200
	fire_next_timer()
	expect("occupied save runs after cooldown expires", ticker.saves, base_saves + 6)
